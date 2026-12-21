import XCTest
@testable import StarkBarCore

final class PerAgentPreferencesTests: XCTestCase {
    private func decode(_ json: String) throws -> StarkBarPreferences {
        try JSONDecoder().decode(StarkBarPreferences.self, from: Data(json.utf8))
    }

    func testSchemaVersionIsFiveAndDefaultsAreSensible() {
        let preferences = StarkBarPreferences()
        XCTAssertEqual(StarkBarPreferences.currentSchemaVersion, 5)
        XCTAssertEqual(preferences.schemaVersion, 5)
        for mascot in MascotKind.allCases {
            let agent = preferences[agent: mascot]
            XCTAssertEqual(agent.integrationMode, .cliHooks)
            XCTAssertEqual(agent.tapAction, .none)
            XCTAssertNil(agent.focusBundleIdentifier)
            XCTAssertNil(agent.tapURL)
            XCTAssertNil(agent.shortcutName)
            XCTAssertFalse(agent.isMuted)
            XCTAssertFalse(agent.isPaused)
            XCTAssertNotNil(preferences.focusBundleIdentifier(for: mascot))
        }
        XCTAssertEqual(preferences.focusBundleIdentifier(for: .ultron), "com.todesktop.230313mzl4w4u92")
        XCTAssertEqual(preferences.focusBundleIdentifier(for: .jarvis), "com.apple.Terminal")
        XCTAssertEqual(preferences.bar, BarPreferences(mode: .todos, limit: 4, criterion: .urgencia, pinned: [], idleStyle: .esmaecidos, effectsIntensityPercent: 100))
        XCTAssertEqual(preferences.presentation, PresentationPreferences(surface: .automatico, hudPosition: .bottomCenter, hudSize: .medium))
        XCTAssertNil(preferences.bar.effectiveLimit)
    }

    func testVersionFourFocusActionMigratesToEveryAgent() throws {
        let decoded = try decode(#"{"schemaVersion":4,"tap":{"action":"focusApp","focusBundleIdentifier":"com.apple.dt.Xcode","launchIfClosed":false}}"#)
        XCTAssertFalse(decoded.tap.launchIfClosed)
        for mascot in MascotKind.allCases {
            XCTAssertEqual(decoded[agent: mascot].tapAction, .focusApp, mascot.rawValue)
            XCTAssertEqual(decoded.focusBundleIdentifier(for: mascot), "com.apple.dt.Xcode", mascot.rawValue)
        }
        XCTAssertEqual(decoded.sanitized().schemaVersion, 5)
        XCTAssertEqual(decoded.bar, BarPreferences())
        XCTAssertEqual(decoded.presentation, PresentationPreferences())
    }

    func testVersionThreeAndOlderMigrateTheSameWay() throws {
        for version in [1, 2, 3] {
            let decoded = try decode(#"{"schemaVersion":\#(version),"tap":{"action":"focusApp"}}"#)
            XCTAssertEqual(decoded[agent: .edith].tapAction, .focusApp, "v\(version)")
            XCTAssertEqual(decoded[agent: .edith].focusBundleIdentifier, "com.microsoft.VSCode", "v\(version)")
        }
    }

    func testVersionFourWithNoActionKeepsAgentDefaults() throws {
        let decoded = try decode(#"{"schemaVersion":4,"tap":{"action":"none","focusBundleIdentifier":"com.microsoft.VSCode"}}"#)
        for mascot in MascotKind.allCases {
            XCTAssertEqual(decoded[agent: mascot].tapAction, .none)
            XCTAssertNil(decoded[agent: mascot].focusBundleIdentifier)
        }
        let customized = try decode(#"{"schemaVersion":4,"tap":{"action":"none","focusBundleIdentifier":"com.apple.Notes"}}"#)
        XCTAssertEqual(customized[agent: .vision].focusBundleIdentifier, "com.apple.Notes")
    }

    func testVersionFiveIsNotMigratedAgain() throws {
        let decoded = try decode(#"{"schemaVersion":5,"tap":{"action":"focusApp"},"agents":{"jarvis":{"tapAction":"copyStatus"}}}"#)
        XCTAssertEqual(decoded[agent: .jarvis].tapAction, .copyStatus)
        XCTAssertEqual(decoded[agent: .ultron].tapAction, .none)
    }

    func testStoreMigratesFromVersionFourOnLoad() throws {
        let defaults = TestDefaults.make(for: self)
        let json = #"{"schemaVersion":4,"hasCompletedOnboarding":true,"tap":{"action":"focusApp","focusBundleIdentifier":"com.apple.Notes"}}"#
        defaults.set(Data(json.utf8), forKey: PreferencesStore.storageKey)
        let store = PreferencesStore(defaults: defaults)
        let loaded = store.load()
        XCTAssertEqual(loaded.schemaVersion, 5)
        XCTAssertEqual(loaded[agent: .friday].tapAction, .focusApp)
        XCTAssertEqual(loaded[agent: .friday].focusBundleIdentifier, "com.apple.Notes")
        store.save(loaded)
        XCTAssertEqual(store.load(), loaded)
    }

    func testBarLimitsAreClamped() {
        var preferences = StarkBarPreferences()
        preferences.bar.limit = 0
        preferences.bar.effectsIntensityPercent = -20
        XCTAssertEqual(preferences.sanitized().bar.limit, 1)
        XCTAssertEqual(preferences.sanitized().bar.effectsIntensityPercent, 0)
        preferences.bar.limit = 99
        preferences.bar.effectsIntensityPercent = 400
        XCTAssertEqual(preferences.sanitized().bar.limit, 8)
        XCTAssertEqual(preferences.sanitized().bar.effectsIntensityPercent, 100)
        preferences.bar.mode = .limitar
        preferences.bar.limit = 3
        XCTAssertEqual(preferences.bar.effectiveLimit, 3)
        preferences.bar.effectsIntensityPercent = 25
        XCTAssertEqual(preferences.bar.effectsIntensity, 0.25, accuracy: 0.0001)
    }

    func testUnknownEnumValuesFallBackToDefaults() throws {
        let decoded = try decode("""
        {"schemaVersion":5,
         "bar":{"mode":"x","criterion":"y","idleStyle":"z","limit":"muitos","pinned":["jarvis","hal"],"effectsIntensityPercent":50.5},
         "presentation":{"surface":"holograma","hudPosition":"meio","hudSize":"gigante"},
         "agents":{"jarvis":{"integrationMode":"telepatia","tapAction":7,"tapURL":3}}}
        """)
        XCTAssertEqual(decoded.bar.mode, .todos)
        XCTAssertEqual(decoded.bar.criterion, .urgencia)
        XCTAssertEqual(decoded.bar.idleStyle, .esmaecidos)
        XCTAssertEqual(decoded.bar.limit, 4)
        XCTAssertEqual(decoded.bar.pinned, [.jarvis])
        XCTAssertEqual(decoded.bar.effectsIntensityPercent, 100)
        XCTAssertEqual(decoded.presentation, PresentationPreferences())
        XCTAssertEqual(decoded[agent: .jarvis].integrationMode, .cliHooks)
        XCTAssertEqual(decoded[agent: .jarvis].tapAction, .none)
        XCTAssertNil(decoded[agent: .jarvis].tapURL)
    }

    func testAgentFieldValidation() {
        var agent = AgentPreferences(focusBundleIdentifier: "../../bin/sh", tapURL: "file:///etc/passwd", shortcutName: "-x")
        XCTAssertEqual(agent.sanitized(), AgentPreferences())
        agent = AgentPreferences(focusBundleIdentifier: " com.example.App ", tapURL: " https://exemplo.com/p ", shortcutName: "  Backup  ")
        let clean = agent.sanitized()
        XCTAssertEqual(clean.focusBundleIdentifier, "com.example.App")
        XCTAssertEqual(clean.tapURL, "https://exemplo.com/p")
        XCTAssertEqual(clean.shortcutName, "Backup")
        XCTAssertNil(AgentPreferences(tapURL: String(repeating: "a", count: 3_000)).sanitized().tapURL)
    }

    func testPresentationSurfaceAutomaticFollowsTheTouchBar() {
        XCTAssertEqual(PresentationSurface.automatico.resolved(hasTouchBar: true), .touchBar)
        XCTAssertEqual(PresentationSurface.automatico.resolved(hasTouchBar: false), .hudFlutuante)
        XCTAssertEqual(PresentationSurface.barraDeMenus.resolved(hasTouchBar: true), .barraDeMenus)
        XCTAssertEqual(PresentationSurface.touchBar.resolved(hasTouchBar: false), .touchBar)
    }

    func testFixedPriorityOrderFollowsTheAgentOrder() {
        var preferences = StarkBarPreferences()
        preferences.appearance.agentOrder = [.vision, .jarvis]
        XCTAssertEqual(preferences.fixedPriorityOrder.prefix(2), [.vision, .jarvis])
    }

    func testExportAndImportCoverEverythingNewWithSortedPinned() throws {
        var preferences = StarkBarPreferences()
        preferences[agent: .friday] = AgentPreferences(
            integrationMode: .alternativeCommand,
            tapAction: .runShortcut,
            focusBundleIdentifier: "com.example.Editor",
            tapURL: "https://exemplo.com",
            shortcutName: "Meu atalho",
            isMuted: true,
            isPaused: true
        )
        preferences.bar = BarPreferences(mode: .limitar, limit: 6, criterion: .ordemFixa, pinned: [.vision, .edith], idleStyle: .ocultos, effectsIntensityPercent: 30)
        preferences.presentation = PresentationPreferences(surface: .barraDeMenus, hudPosition: .topLeft, hudSize: .small)
        preferences.tap.launchIfClosed = false
        let data = try PreferencesArchive.encode(preferences, exportedAt: Date(timeIntervalSince1970: 0))
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains(#""schemaVersion" : 5"#))
        XCTAssertTrue(text.contains(#""hudPosition" : "topLeft""#))
        XCTAssertEqual(try PreferencesArchive.decode(data), preferences)
        XCTAssertEqual(try PreferencesArchive.encode(preferences, exportedAt: Date(timeIntervalSince1970: 0)), data)
    }

    func testImportingAnOlderArchiveMigratesTheGlobalTap() throws {
        let json = #"{"exportedBy":"Stark Bar","exportedAt":"2027-01-15T08:00:00Z","schemaVersion":4,"preferences":{"schemaVersion":4,"tap":{"action":"focusApp","focusBundleIdentifier":"com.apple.Notes"}}}"#
        let result = try PreferencesArchive.decode(Data(json.utf8))
        XCTAssertEqual(result.schemaVersion, 5)
        for mascot in MascotKind.allCases {
            XCTAssertEqual(result[agent: mascot].tapAction, .focusApp)
            XCTAssertEqual(result[agent: mascot].focusBundleIdentifier, "com.apple.Notes")
        }
    }

    func testImportRejectsHostileValuesInsideAgents() throws {
        let json = #"{"exportedBy":"Stark Bar","exportedAt":"2027-01-15T08:00:00Z","schemaVersion":5,"preferences":{"schemaVersion":5,"agents":{"jarvis":{"tapAction":"openURL","tapURL":"javascript:alert(1)","shortcutName":"a\nb","focusBundleIdentifier":"/bin/sh"}},"bar":{"limit":500,"effectsIntensityPercent":-9}}}"#
        let result = try PreferencesArchive.decode(Data(json.utf8))
        XCTAssertNil(result[agent: .jarvis].tapURL)
        XCTAssertNil(result[agent: .jarvis].shortcutName)
        XCTAssertNil(result[agent: .jarvis].focusBundleIdentifier)
        XCTAssertEqual(result.bar.limit, 8)
        XCTAssertEqual(result.bar.effectsIntensityPercent, 0)
    }

    func testPauseAndMuteHelpers() {
        var preferences = StarkBarPreferences()
        preferences[agent: .edith].isPaused = true
        preferences[agent: .vision].isMuted = true
        XCTAssertTrue(preferences.isPaused(.edith))
        XCTAssertFalse(preferences.isPaused(.vision))
        XCTAssertTrue(preferences.isMuted(.vision))
    }
}
