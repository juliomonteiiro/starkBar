import XCTest
@testable import StarkBarCore

final class PreferencesModelTests: XCTestCase {
    private let legacyJSON = """
    {
        "completedFeedbackSeconds": 7,
        "errorFeedbackSeconds": 9,
        "inactivityTimeoutSeconds": 1800,
        "staleWorkTimeoutSeconds": 300,
        "enabledMascots": ["ultron"],
        "serverPort": 54010,
        "forcesReducedMotion": true,
        "attentionAfterSeconds": 20,
        "urgentAfterSeconds": 60
    }
    """

    private func decode(_ json: String) throws -> StarkBarPreferences {
        try JSONDecoder().decode(StarkBarPreferences.self, from: Data(json.utf8))
    }

    func testDefaults() {
        let preferences = StarkBarPreferences()
        XCTAssertEqual(preferences.schemaVersion, 6)
        XCTAssertFalse(preferences.hasCompletedOnboarding)
        XCTAssertEqual(preferences.appearance.glowIntensity, 1.0)
        XCTAssertEqual(preferences.appearance.hologramScale, 1.0)
        XCTAssertEqual(preferences.appearance.agentOrder, MascotKind.allCases)
        XCTAssertTrue(preferences.tap.launchIfClosed)
        XCTAssertEqual(preferences.touchBar.recoverySeconds, 3)
        XCTAssertTrue(preferences.touchBar.recoveryEnabled)
        XCTAssertFalse(preferences.touchBar.showsIdleAgents)
        XCTAssertEqual(preferences.touchBar.effectiveRecoverySeconds, 3)
        for mascot in MascotKind.allCases {
            let agent = preferences[agent: mascot]
            XCTAssertNil(agent.displayName)
            XCTAssertNil(agent.accentColor)
            XCTAssertTrue(agent.glitchOnFailure && agent.urgencyEscalation && agent.subagentSatellites)
            XCTAssertEqual(preferences.displayName(for: mascot), mascot.displayName)
        }
    }

    func testLegacyJSONWithoutSchemaVersionKeepsEveryStoredValue() throws {
        let decoded = try decode(legacyJSON)
        XCTAssertEqual(decoded.schemaVersion, 1)
        XCTAssertEqual(decoded.completedFeedbackSeconds, 7)
        XCTAssertEqual(decoded.errorFeedbackSeconds, 9)
        XCTAssertEqual(decoded.staleWorkTimeoutSeconds, 300)
        XCTAssertEqual(decoded.enabledMascots, Set([MascotKind.ultron] + MascotKind.introducedInSchemaVersion4))
        XCTAssertEqual(decoded.serverPort, 54_010)
        XCTAssertTrue(decoded.forcesReducedMotion)
        XCTAssertEqual(decoded.attentionAfterSeconds, 20)
        XCTAssertEqual(decoded.urgentAfterSeconds, 60)
        XCTAssertEqual(decoded.appearance, AppearancePreferences())
        XCTAssertEqual(decoded.tap, TapPreferences())
        XCTAssertEqual(decoded.touchBar, TouchBarPreferences())
        XCTAssertEqual(decoded.sanitized().schemaVersion, 6)
    }

    func testEmptyObjectDecodesToStandard() throws {
        XCTAssertEqual(try decode("{}").sanitized(), .standard)
    }

    func testCurrentFormatRoundTrips() throws {
        var preferences = StarkBarPreferences()
        preferences.appearance = AppearancePreferences(glowIntensity: 1.3, hologramScale: 0.9, agentOrder: [.ultron, .jarvis])
        preferences[agent: .jarvis] = AgentPreferences(displayName: "Friday", accentColor: AccentColor(hex: "#12ABef"), glitchOnFailure: false)
        preferences.tap = TapPreferences(launchIfClosed: false)
        preferences[agent: .ultron].tapAction = .runShortcut
        preferences[agent: .ultron].shortcutName = "Meu atalho"
        preferences.touchBar = TouchBarPreferences(recoverySeconds: 10, recoveryEnabled: false, showsIdleAgents: true)
        let data = try JSONEncoder().encode(preferences)
        XCTAssertEqual(try JSONDecoder().decode(StarkBarPreferences.self, from: data), preferences)
        XCTAssertNil(preferences.touchBar.effectiveRecoverySeconds)
    }

    func testUnknownAgentsAndFieldsAreIgnored() throws {
        let decoded = try decode("""
        {"schemaVersion":4,"enabledMascots":["jarvis","hal"],"agents":{"hal":{"displayName":"X"},"jarvis":{"displayName":"J"}},"futuro":1}
        """)
        XCTAssertEqual(decoded.enabledMascots, [.jarvis])
        XCTAssertEqual(decoded[agent: .jarvis].displayName, "J")
        XCTAssertEqual(Set(decoded.agents.keys), Set(MascotKind.allCases))
    }

    func testUnknownTapActionFallsBackToNone() throws {
        XCTAssertEqual(try decode(#"{"schemaVersion":5,"agents":{"jarvis":{"tapAction":"explodir"}}}"#)[agent: .jarvis].tapAction, .none)
        XCTAssertEqual(try decode(#"{"tap":{"action":"explodir"}}"#)[agent: .jarvis].tapAction, .none)
    }

    func testInvalidAccentColorOnDiskBecomesNil() throws {
        let decoded = try decode(#"{"agents":{"jarvis":{"accentColor":"vermelho"}}}"#)
        XCTAssertNil(decoded[agent: .jarvis].accentColor)
    }

    func testSanitizedClampsEveryNewLimit() {
        var preferences = StarkBarPreferences()
        preferences.appearance.glowIntensity = 9
        preferences.appearance.hologramScale = 0.1
        preferences.touchBar.recoverySeconds = 500
        XCTAssertEqual(preferences.sanitized().appearance.glowIntensity, 1.5)
        XCTAssertEqual(preferences.sanitized().appearance.hologramScale, 0.8)
        XCTAssertEqual(preferences.sanitized().touchBar.recoverySeconds, 30)

        preferences.appearance.glowIntensity = -3
        preferences.appearance.hologramScale = 7
        preferences.touchBar.recoverySeconds = 0
        XCTAssertEqual(preferences.sanitized().appearance.glowIntensity, 0.5)
        XCTAssertEqual(preferences.sanitized().appearance.hologramScale, 1.0)
        XCTAssertEqual(preferences.sanitized().touchBar.recoverySeconds, 1)
    }

    func testNonFiniteValuesFallBackToDefaults() {
        var preferences = StarkBarPreferences()
        preferences.appearance.glowIntensity = .nan
        preferences.appearance.hologramScale = .infinity
        preferences.touchBar.recoverySeconds = .nan
        let result = preferences.sanitized()
        XCTAssertEqual(result.appearance.glowIntensity, 1.0)
        XCTAssertEqual(result.appearance.hologramScale, 1.0)
        XCTAssertEqual(result.touchBar.recoverySeconds, 3)
    }

    func testSanitizedKeepsExistingLimits() {
        var preferences = StarkBarPreferences()
        preferences.completedFeedbackSeconds = 999
        preferences.attentionAfterSeconds = 100
        preferences.urgentAfterSeconds = 50
        let result = preferences.sanitized()
        XCTAssertEqual(result.completedFeedbackSeconds, 30)
        XCTAssertEqual(result.urgentAfterSeconds, 105)
    }

    func testAgentOrderIsAlwaysAValidPermutation() throws {
        let novos = MascotKind.introducedInSchemaVersion4
        XCTAssertEqual(AppearancePreferences.validOrder([]), MascotKind.allCases)
        XCTAssertEqual(AppearancePreferences.validOrder([.ultron, .ultron, .jarvis, .ultron]), [.ultron, .jarvis] + novos)
        XCTAssertEqual(AppearancePreferences.validOrder([.ultron]), [.ultron, .jarvis] + novos)
        XCTAssertEqual(AppearancePreferences(agentOrder: [.jarvis, .jarvis]).agentOrder, [.jarvis, .ultron] + novos)

        var appearance = AppearancePreferences()
        appearance.agentOrder = [.ultron, .ultron]
        XCTAssertEqual(appearance.agentOrder, [.ultron, .jarvis] + novos)

        let decoded = try decode(#"{"appearance":{"agentOrder":["ultron","hal","ultron","jarvis","jarvis"]}}"#)
        XCTAssertEqual(decoded.appearance.agentOrder, [.ultron, .jarvis] + novos)
        XCTAssertEqual(try decode(#"{"appearance":{"agentOrder":["hal"]}}"#).appearance.agentOrder, MascotKind.allCases)
        XCTAssertEqual(StarkBarPreferences().orderedMascots, MascotKind.allCases)
    }

    func testBundleIdentifierValidation() {
        for valid in ["com.microsoft.VSCode", "com.apple.dt.Xcode", "com.1password.1password", "a.b", "org.my-app.Tool"] {
            XCTAssertTrue(TapPreferences.isValid(bundleIdentifier: valid), valid)
        }
        let tooLong = "com." + String(repeating: "a", count: 160)
        for invalid in ["", "semponto", "com..app", ".com.app", "com.app.", "com app.x", "com.app/../x", "/Applications/Xcode.app",
                        "~/app.x", "com.ápp.x", "com.app\n.x", "a;rm -rf.x", tooLong] {
            XCTAssertFalse(TapPreferences.isValid(bundleIdentifier: invalid), invalid)
        }
        var preferences = StarkBarPreferences()
        preferences[agent: .jarvis].focusBundleIdentifier = "/Applications/Xcode.app"
        XCTAssertNil(preferences.sanitized()[agent: .jarvis].focusBundleIdentifier)
        XCTAssertEqual(preferences.sanitized().focusBundleIdentifier(for: .jarvis), AgentPreferences.DefaultApps.terminal)
        preferences[agent: .jarvis].focusBundleIdentifier = "  com.apple.dt.Xcode \n"
        XCTAssertEqual(preferences.sanitized()[agent: .jarvis].focusBundleIdentifier, "com.apple.dt.Xcode")
    }

    func testDisplayNameIsCleanedAndLimited() {
        var preferences = StarkBarPreferences()
        preferences[agent: .jarvis].displayName = "  Jar\u{0007}vis\n\t2 \u{202E}"
        XCTAssertEqual(preferences.sanitized()[agent: .jarvis].displayName, "Jarvis2")
        preferences[agent: .jarvis].displayName = String(repeating: "A", count: 200)
        XCTAssertEqual(preferences.sanitized()[agent: .jarvis].displayName?.count, AgentPreferences.Limits.displayNameLength)
        preferences[agent: .jarvis].displayName = " \n\u{0000} "
        XCTAssertNil(preferences.sanitized()[agent: .jarvis].displayName)
        preferences[agent: .jarvis].displayName = "Atlas Ação"
        XCTAssertEqual(preferences.sanitized().displayName(for: .jarvis), "Atlas Ação")
    }

    func testAccentColorParsing() {
        XCTAssertEqual(AccentColor(hex: "#FF8000"), AccentColor(red: 255, green: 128, blue: 0))
        XCTAssertEqual(AccentColor(hex: "ff8000")?.hex, "#FF8000")
        for invalid in ["", "#FFF", "#GG0000", "#FF80001", "rgb(1,2,3)", "#ÿÿÿÿÿÿ", "0x00FF00"] {
            XCTAssertNil(AccentColor(hex: invalid), invalid)
        }
        let color = AccentColor(redComponent: 2, greenComponent: -1, blueComponent: .nan)
        XCTAssertEqual(color, AccentColor(red: 255, green: 0, blue: 0))
        XCTAssertEqual(AccentColor(red: 255, green: 0, blue: 51).blueComponent, 0.2, accuracy: 0.0001)
    }

    func testResetBySection() {
        var preferences = customized()
        preferences.reset(.assistants)
        XCTAssertEqual(preferences.enabledMascots, Set(MascotKind.allCases))
        XCTAssertEqual(preferences[agent: .ultron], AgentPreferences())
        XCTAssertEqual(preferences[agent: .jarvis].tapAction, .openURL)
        XCTAssertEqual(preferences[agent: .jarvis].integrationMode, IntegrationMode.standard)
        XCTAssertEqual(preferences.appearance.glowIntensity, 1.4)
        XCTAssertEqual(preferences.serverPort, 54_500)

        preferences = customized()
        preferences.reset(.appearance)
        XCTAssertEqual(preferences.appearance, AppearancePreferences())
        XCTAssertEqual(preferences.completedFeedbackSeconds, 9)

        preferences = customized()
        preferences.reset(.behavior)
        XCTAssertEqual(preferences.completedFeedbackSeconds, StarkBarPreferences.Defaults.completedFeedbackSeconds)
        XCTAssertEqual(preferences.errorFeedbackSeconds, StarkBarPreferences.Defaults.errorFeedbackSeconds)
        XCTAssertEqual(preferences.attentionAfterSeconds, StarkBarPreferences.Defaults.attentionAfterSeconds)
        XCTAssertEqual(preferences.urgentAfterSeconds, StarkBarPreferences.Defaults.urgentAfterSeconds)
        XCTAssertFalse(preferences.forcesReducedMotion)
        XCTAssertEqual(preferences.bar, BarPreferences())
        XCTAssertEqual(preferences.presentation, PresentationPreferences())
        XCTAssertEqual(preferences.inactivityTimeoutSeconds, 600)

        preferences = customized()
        preferences.reset(.touch)
        XCTAssertEqual(preferences.tap, TapPreferences())
        XCTAssertEqual(preferences.touchBar, TouchBarPreferences())
        XCTAssertEqual(preferences[agent: .jarvis].tapAction, .none)
        XCTAssertNil(preferences[agent: .jarvis].tapURL)
        XCTAssertFalse(preferences[agent: .jarvis].isPaused)
        XCTAssertEqual(preferences[agent: .ultron].displayName, "Outro")
        XCTAssertEqual(preferences.bar, customized().bar)
        XCTAssertEqual(preferences.appearance.hologramScale, 0.85)
    }

    func testAdvancedResetNeverTouchesThePortUnlessAsked() {
        var preferences = customized()
        preferences.reset(.advanced)
        XCTAssertEqual(preferences.serverPort, 54_500)
        XCTAssertEqual(preferences.inactivityTimeoutSeconds, StarkBarPreferences.Defaults.inactivityTimeoutSeconds)
        XCTAssertEqual(preferences.staleWorkTimeoutSeconds, StarkBarPreferences.Defaults.staleWorkTimeoutSeconds)
        XCTAssertFalse(preferences.enabledMascots.isEmpty)
        XCTAssertEqual(preferences.completedFeedbackSeconds, 9)

        preferences.reset(.advanced, includingServerPort: true)
        XCTAssertEqual(preferences.serverPort, StarkBarPreferences.Defaults.serverPort)

        preferences = customized()
        preferences.reset(.touch, includingServerPort: true)
        XCTAssertEqual(preferences.serverPort, 54_500)
    }

    func testResetAllKeepsThePortByDefault() {
        var preferences = customized()
        preferences.resetAll()
        var expected = StarkBarPreferences()
        expected.serverPort = 54_500
        XCTAssertEqual(preferences, expected)
        preferences.resetAll(includingServerPort: true)
        XCTAssertEqual(preferences, .standard)
    }

    func testEverySectionIsCovered() {
        XCTAssertEqual(PreferencesSection.allCases.map(\.rawValue), ["assistants", "appearance", "behavior", "touch", "stats", "advanced"])
        for section in PreferencesSection.allCases {
            var preferences = customized()
            preferences.reset(section, includingServerPort: true)
            XCTAssertNotEqual(preferences, customized(), "\(section)")
        }
    }

    private func customized() -> StarkBarPreferences {
        var preferences = StarkBarPreferences()
        preferences.enabledMascots = [.jarvis]
        preferences[agent: .ultron] = AgentPreferences(displayName: "Outro", accentColor: AccentColor(hex: "#00FF00"), subagentSatellites: false)
        preferences.appearance = AppearancePreferences(glowIntensity: 1.4, hologramScale: 0.85, agentOrder: [.ultron, .jarvis])
        preferences.completedFeedbackSeconds = 9
        preferences.errorFeedbackSeconds = 11
        preferences.attentionAfterSeconds = 30
        preferences.urgentAfterSeconds = 90
        preferences.forcesReducedMotion = true
        preferences.inactivityTimeoutSeconds = 600
        preferences.staleWorkTimeoutSeconds = 120
        preferences.serverPort = 54_500
        preferences.tap = TapPreferences(launchIfClosed: false)
        preferences[agent: .jarvis].tapAction = .openURL
        preferences[agent: .jarvis].tapURL = "https://exemplo.com"
        preferences[agent: .jarvis].isPaused = true
        preferences[agent: .jarvis].integrationMode = .manual
        preferences.bar = BarPreferences(mode: .limitar, limit: 2, criterion: .recente, pinned: [.ultron], idleStyle: .ocultos, effectsIntensityPercent: 40)
        preferences.presentation = PresentationPreferences(surface: .hudFlutuante, hudPosition: .topRight, hudSize: .large)
        preferences.touchBar = TouchBarPreferences(recoverySeconds: 12, recoveryEnabled: false, showsIdleAgents: true)
        preferences.stats = StatsPreferences(isEnabled: false, style: .barras, refreshSeconds: .fiveSeconds, temperatureUnit: .fahrenheit)
        return preferences
    }
}
