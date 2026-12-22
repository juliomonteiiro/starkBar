import XCTest
@testable import StarkBarCore

final class StatsPreferencesTests: XCTestCase {
    private func decode(_ json: String) throws -> StarkBarPreferences {
        try JSONDecoder().decode(StarkBarPreferences.self, from: Data(json.utf8))
    }

    private func decodeStats(_ json: String) throws -> StatsPreferences {
        try JSONDecoder().decode(StatsPreferences.self, from: Data(json.utf8))
    }

    private func customStats() -> StatsPreferences {
        var stats = StatsPreferences(
            isEnabled: false,
            metrics: [
                MetricSelection(metric: .temperature, isOn: true),
                MetricSelection(metric: .cpu, isOn: false),
                MetricSelection(metric: .fan, isOn: true)
            ],
            style: .barras,
            refreshSeconds: .fiveSeconds,
            temperatureUnit: .fahrenheit,
            showsLabels: false,
            compactAutomatically: false
        )
        stats.setThresholds(MetricThresholds(attention: 50, critical: 80), for: .cpu)
        return stats
    }

    func testDefaults() {
        let stats = StatsPreferences()
        XCTAssertTrue(stats.isEnabled)
        XCTAssertEqual(stats.metrics.map(\.metric), SystemMetric.defaultOrder)
        XCTAssertEqual(stats.enabledMetrics, [.cpu, .memory, .gpu, .storage, .temperature])
        XCTAssertEqual(stats.style, .aneis)
        XCTAssertEqual(stats.refreshSeconds, .twoSeconds)
        XCTAssertEqual(stats.refreshInterval, 2)
        XCTAssertEqual(stats.temperatureUnit, .celsius)
        XCTAssertTrue(stats.showsLabels)
        XCTAssertTrue(stats.compactAutomatically)
        XCTAssertEqual(stats.thresholdPolicy, .standard)
        XCTAssertEqual(Set(stats.thresholds.keys), [.cpu, .memory, .gpu, .storage, .temperature])
        XCTAssertEqual(StarkBarPreferences().stats, stats)
        XCTAssertEqual(StarkBarPreferences.statsIntroducedInSchemaVersion, 6)
        XCTAssertEqual(StarkBarPreferences.currentSchemaVersion, 6)
    }

    func testEnumRawValuesAreStable() {
        XCTAssertEqual(StatsStyle.allCases.map(\.rawValue), ["aneis", "barras"])
        XCTAssertEqual(StatsRefreshInterval.allCases.map(\.rawValue), [1, 2, 5])
        XCTAssertEqual(StatsRefreshInterval.allCases.map(\.seconds), [1, 2, 5])
    }

    func testRefreshIntervalSnapsToTheNearestAllowedValue() throws {
        XCTAssertEqual(try decodeStats(#"{"refreshSeconds":1}"#).refreshSeconds, .oneSecond)
        XCTAssertEqual(try decodeStats(#"{"refreshSeconds":3}"#).refreshSeconds, .twoSeconds)
        XCTAssertEqual(try decodeStats(#"{"refreshSeconds":4}"#).refreshSeconds, .fiveSeconds)
        XCTAssertEqual(try decodeStats(#"{"refreshSeconds":0}"#).refreshSeconds, .oneSecond)
        XCTAssertEqual(try decodeStats(#"{"refreshSeconds":999}"#).refreshSeconds, .fiveSeconds)
        XCTAssertEqual(try decodeStats(#"{"refreshSeconds":-7}"#).refreshSeconds, .oneSecond)
        XCTAssertEqual(try decodeStats(#"{"refreshSeconds":2.5}"#).refreshSeconds, .twoSeconds)
        XCTAssertEqual(try decodeStats(#"{"refreshSeconds":"rapido"}"#).refreshSeconds, .twoSeconds)
    }

    func testUnknownValuesFallBackToDefaults() throws {
        let stats = try decodeStats("""
        {"isEnabled":"sim","style":"neon","temperatureUnit":"kelvin","showsLabels":3,"compactAutomatically":null,
         "metrics":"cpu","thresholds":[1,2],"futuro":true}
        """)
        XCTAssertEqual(stats, StatsPreferences())
    }

    func testPartialStatsKeepWhatIsValid() throws {
        let stats = try decodeStats(#"{"style":"barras","temperatureUnit":"fahrenheit","showsLabels":false}"#)
        XCTAssertEqual(stats.style, .barras)
        XCTAssertEqual(stats.temperatureUnit, .fahrenheit)
        XCTAssertFalse(stats.showsLabels)
        XCTAssertTrue(stats.isEnabled)
        XCTAssertEqual(stats.metrics, StatsPreferences().metrics)
    }

    func testMissingDuplicateAndUnknownMetricsAreRepaired() throws {
        let stats = try decodeStats("""
        {"metrics":[
            {"metric":"gpu","isOn":false},
            {"metric":"cpu","isOn":true},
            {"metric":"gpu","isOn":true},
            {"metric":"holograma","isOn":true},
            {"isOn":true},
            "memory",
            {"metric":"fan","isOn":"talvez"}
        ]}
        """)
        XCTAssertEqual(stats.metrics.map(\.metric), [.gpu, .cpu, .fan, .memory, .storage, .temperature, .network, .battery])
        XCTAssertEqual(Set(stats.metrics.map(\.metric)), Set(SystemMetric.allCases))
        XCTAssertFalse(stats.isOn(.gpu))
        XCTAssertTrue(stats.isOn(.cpu))
        XCTAssertFalse(stats.isOn(.fan))
        XCTAssertTrue(stats.isOn(.memory))
        XCTAssertFalse(stats.isOn(.network))
    }

    func testInitializerAlsoCompletesAndDeduplicates() {
        let stats = StatsPreferences(metrics: [
            MetricSelection(metric: .fan, isOn: true),
            MetricSelection(metric: .fan, isOn: false)
        ])
        XCTAssertEqual(stats.metrics.count, SystemMetric.allCases.count)
        XCTAssertEqual(stats.metrics.first, MetricSelection(metric: .fan, isOn: true))
        XCTAssertEqual(stats.metrics.map(\.metric).dropFirst(), [.cpu, .memory, .gpu, .storage, .temperature, .network, .battery])
        XCTAssertEqual(StatsPreferences(metrics: []).metrics, StatsPreferences().metrics)
    }

    func testEmptyMetricListIsAllowedWhenEveryMetricIsOff() {
        var stats = StatsPreferences()
        for metric in SystemMetric.allCases {
            stats.setOn(metric, false)
        }
        XCTAssertEqual(stats.enabledMetrics, [])
        XCTAssertEqual(stats.sanitized().enabledMetrics, [])
        XCTAssertEqual(stats.sanitized().metrics.count, SystemMetric.allCases.count)
    }

    func testMovingAndTogglingMetrics() {
        var stats = StatsPreferences()
        stats.moveMetric(at: 0, by: 1)
        XCTAssertEqual(stats.metrics.prefix(2).map(\.metric), [.memory, .cpu])
        stats.moveMetric(at: 0, by: -1)
        stats.moveMetric(at: 99, by: 1)
        stats.moveMetric(at: 7, by: 1)
        XCTAssertEqual(stats.metrics.prefix(2).map(\.metric), [.memory, .cpu])
        stats.setOn(.network, true)
        XCTAssertTrue(stats.enabledMetrics.contains(.network))
        XCTAssertEqual(stats.enabledMetrics, [.memory, .cpu, .gpu, .storage, .temperature, .network])
    }

    func testThresholdsAreClampedAndInvertedLimitsAreFixed() throws {
        let stats = try decodeStats("""
        {"thresholds":{
            "cpu":{"attention":95,"critical":40},
            "memory":{"attention":-10,"critical":900},
            "gpu":{"attention":60,"critical":60},
            "temperature":{"attention":5,"critical":400},
            "storage":{"attention":"x"},
            "network":{"attention":10,"critical":20},
            "holograma":{"attention":10,"critical":20}
        }}
        """)
        XCTAssertEqual(stats.thresholds(for: .cpu), MetricThresholds(attention: 40, critical: 95))
        XCTAssertEqual(stats.thresholds(for: .memory), MetricThresholds(attention: 1, critical: 100))
        XCTAssertEqual(stats.thresholds(for: .gpu), MetricThresholds(attention: 60, critical: 61))
        XCTAssertEqual(stats.thresholds(for: .temperature), MetricThresholds(attention: 30, critical: 120))
        XCTAssertEqual(stats.thresholds(for: .storage), MetricThresholds.defaults(for: .storage))
        XCTAssertNil(stats.thresholds(for: .network))
        XCTAssertEqual(Set(stats.thresholds.keys), [.cpu, .memory, .gpu, .storage, .temperature])
        for (metric, value) in stats.thresholds {
            XCTAssertLessThan(value.attention, value.critical, "\(metric)")
        }
    }

    func testSettingThresholdsThroughTheAPISanitizesThem() {
        var stats = StatsPreferences()
        stats.setThresholds(MetricThresholds(attention: 99, critical: 20), for: .cpu)
        XCTAssertEqual(stats.thresholds(for: .cpu), MetricThresholds(attention: 20, critical: 99))
        stats.setThresholds(MetricThresholds(attention: 10, critical: 20), for: .fan)
        XCTAssertNil(stats.thresholds(for: .fan))
        stats.thresholds[.memory] = MetricThresholds(attention: 90, critical: 10)
        XCTAssertEqual(stats.sanitized().thresholds(for: .memory), MetricThresholds(attention: 10, critical: 90))
        XCTAssertEqual(stats.thresholdPolicy.level(for: .percent(.cpu, fraction: 0.5)), .attention)
    }

    func testRoundTripThroughJSON() throws {
        let stats = customStats()
        let data = try JSONEncoder().encode(stats)
        XCTAssertEqual(try JSONDecoder().decode(StatsPreferences.self, from: data), stats)
        var preferences = StarkBarPreferences()
        preferences.stats = stats
        let whole = try JSONEncoder().encode(preferences)
        XCTAssertEqual(try JSONDecoder().decode(StarkBarPreferences.self, from: whole), preferences)
        XCTAssertEqual(try JSONDecoder().decode(StarkBarPreferences.self, from: whole).stats.enabledMetrics, [.temperature, .fan, .memory, .gpu, .storage])
    }

    func testEncodingIsDeterministic() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let first = try encoder.encode(customStats())
        XCTAssertEqual(try encoder.encode(customStats()), first)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: first) as? [String: Any])
        XCTAssertEqual(object["refreshSeconds"] as? Int, 5)
        XCTAssertEqual(object["style"] as? String, "barras")
        XCTAssertEqual(object["temperatureUnit"] as? String, "fahrenheit")
        let metrics = try XCTUnwrap(object["metrics"] as? [[String: Any]])
        XCTAssertEqual(metrics.first?["metric"] as? String, "temperature")
        XCTAssertEqual(metrics.count, SystemMetric.allCases.count)
    }

    func testVersionFiveMigratesToStatsOnWithDefaultMetrics() throws {
        let decoded = try decode(#"{"schemaVersion":5,"serverPort":54010,"hasCompletedOnboarding":true}"#)
        XCTAssertEqual(decoded.stats, StatsPreferences())
        XCTAssertTrue(decoded.stats.isEnabled)
        XCTAssertEqual(decoded.stats.enabledMetrics, [.cpu, .memory, .gpu, .storage, .temperature])
        XCTAssertEqual(decoded.sanitized().schemaVersion, 6)
        XCTAssertEqual(decoded.serverPort, 54_010)
        XCTAssertTrue(decoded.hasCompletedOnboarding)
    }

    func testOlderVersionsAlsoGetDefaultStats() throws {
        for version in [1, 2, 3, 4, 5] {
            let decoded = try decode(#"{"schemaVersion":\#(version),"stats":{"isEnabled":false,"style":"barras"}}"#)
            XCTAssertEqual(decoded.stats, StatsPreferences(), "v\(version)")
            XCTAssertEqual(decoded.sanitized().schemaVersion, 6, "v\(version)")
        }
        XCTAssertEqual(try decode("{}").stats, StatsPreferences())
    }

    func testVersionSixKeepsStoredStats() throws {
        let decoded = try decode(#"{"schemaVersion":6,"stats":{"isEnabled":false,"style":"barras","refreshSeconds":5}}"#)
        XCTAssertFalse(decoded.stats.isEnabled)
        XCTAssertEqual(decoded.stats.style, .barras)
        XCTAssertEqual(decoded.stats.refreshSeconds, .fiveSeconds)
    }

    func testCorruptedStatsBlockFallsBackToDefaults() throws {
        XCTAssertEqual(try decode(#"{"schemaVersion":6,"stats":"quebrado"}"#).stats, StatsPreferences())
        XCTAssertEqual(try decode(#"{"schemaVersion":6,"stats":[1,2]}"#).stats, StatsPreferences())
        XCTAssertEqual(try decode(#"{"schemaVersion":6,"stats":null}"#).stats, StatsPreferences())
    }

    func testStoreMigratesFromVersionFiveOnLoadAndPersistsStats() throws {
        let defaults = TestDefaults.make(for: self)
        let json = #"{"schemaVersion":5,"hasCompletedOnboarding":true,"serverPort":54010}"#
        defaults.set(Data(json.utf8), forKey: PreferencesStore.storageKey)
        let store = PreferencesStore(defaults: defaults)
        var loaded = store.load()
        XCTAssertEqual(loaded.schemaVersion, 6)
        XCTAssertEqual(loaded.stats, StatsPreferences())
        loaded.stats = customStats()
        store.save(loaded)
        XCTAssertEqual(store.load().stats, customStats())
        let data = try XCTUnwrap(defaults.data(forKey: PreferencesStore.storageKey))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNotNil(object["stats"])
        XCTAssertEqual(object["schemaVersion"] as? Int, 6)
    }

    func testSanitizedRepairsEverythingAtOnce() {
        var preferences = StarkBarPreferences()
        preferences.stats.metrics = [
            MetricSelection(metric: .fan, isOn: true),
            MetricSelection(metric: .fan, isOn: false)
        ]
        preferences.stats.thresholds = [.cpu: MetricThresholds(attention: 99, critical: 10)]
        let clean = preferences.sanitized().stats
        XCTAssertEqual(clean.metrics.count, SystemMetric.allCases.count)
        XCTAssertEqual(clean.thresholds(for: .cpu), MetricThresholds(attention: 10, critical: 99))
        XCTAssertEqual(Set(clean.thresholds.keys), [.cpu, .memory, .gpu, .storage, .temperature])
    }

    func testExportAndImportCoverStats() throws {
        var preferences = StarkBarPreferences()
        preferences.stats = customStats()
        let data = try PreferencesArchive.encode(preferences, exportedAt: Date(timeIntervalSince1970: 0))
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains(#""schemaVersion" : 6"#))
        XCTAssertTrue(text.contains(#""temperatureUnit" : "fahrenheit""#))
        XCTAssertEqual(try PreferencesArchive.decode(data), preferences)
        XCTAssertEqual(try PreferencesArchive.decode(data).stats, customStats())
        XCTAssertEqual(try PreferencesArchive.encode(preferences, exportedAt: Date(timeIntervalSince1970: 0)), data)
    }

    func testImportingAVersionFiveArchiveGivesDefaultStats() throws {
        let json = #"{"exportedBy":"Stark Bar","exportedAt":"2027-01-15T08:00:00Z","schemaVersion":5,"preferences":{"schemaVersion":5,"serverPort":54010}}"#
        let result = try PreferencesArchive.decode(Data(json.utf8))
        XCTAssertEqual(result.schemaVersion, 6)
        XCTAssertEqual(result.stats, StatsPreferences())
        XCTAssertEqual(result.serverPort, 54_010)
    }

    func testImportSanitizesHostileStatsValues() throws {
        let json = """
        {"exportedBy":"Stark Bar","exportedAt":"2027-01-15T08:00:00Z","schemaVersion":6,"preferences":{"schemaVersion":6,
        "stats":{"refreshSeconds":86400,"metrics":[{"metric":"cpu","isOn":true},{"metric":"cpu","isOn":false}],
        "thresholds":{"cpu":{"attention":1e308,"critical":-1e308}}}}}
        """
        let result = try PreferencesArchive.decode(Data(json.utf8))
        XCTAssertEqual(result.stats.refreshSeconds, .fiveSeconds)
        XCTAssertEqual(result.stats.metrics.count, SystemMetric.allCases.count)
        XCTAssertTrue(result.stats.isOn(.cpu))
        let cpu = result.stats.thresholds(for: .cpu)
        XCTAssertEqual(cpu, MetricThresholds(attention: 1, critical: 100))
    }

    func testResettingStatsRestoresOnlyTheStatsSection() {
        var preferences = StarkBarPreferences()
        preferences.stats = customStats()
        preferences.serverPort = 54_500
        preferences.bar.limit = 2
        preferences.reset(.stats)
        XCTAssertEqual(preferences.stats, StatsPreferences())
        XCTAssertEqual(preferences.serverPort, 54_500)
        XCTAssertEqual(preferences.bar.limit, 2)
    }

    func testOtherSectionsDoNotTouchStats() {
        for section in PreferencesSection.allCases where section != .stats {
            var preferences = StarkBarPreferences()
            preferences.stats = customStats()
            preferences.reset(section, includingServerPort: true)
            XCTAssertEqual(preferences.stats, customStats(), "\(section)")
        }
    }

    func testResetAllRestoresStats() {
        var preferences = StarkBarPreferences()
        preferences.stats = customStats()
        preferences.resetAll()
        XCTAssertEqual(preferences.stats, StatsPreferences())
    }

    func testStatsSectionIsRegistered() {
        XCTAssertTrue(PreferencesSection.allCases.contains(.stats))
        XCTAssertEqual(PreferencesSection(rawValue: "stats"), .stats)
    }
}
