import Foundation

struct AgentPreferences: Codable, Equatable, Sendable {
    enum Defaults {
        static let glitchOnFailure = true
        static let urgencyEscalation = true
        static let subagentSatellites = true
        static let integrationMode = IntegrationMode.standard
        static let tapAction = TapAction.none
        static let isMuted = false
        static let isPaused = false
    }

    enum Limits {
        static let displayNameLength = 24
    }

    enum DefaultApps {
        static let terminal = "com.apple.Terminal"
        static let cursor = "com.todesktop.230313mzl4w4u92"

        static func bundleIdentifier(for mascot: MascotKind) -> String? {
            switch mascot {
            case .jarvis, .friday, .edith, .vision:
                return terminal
            case .ultron:
                return cursor
            }
        }
    }

    var displayName: String?
    var accentColor: AccentColor?
    var glitchOnFailure: Bool
    var urgencyEscalation: Bool
    var subagentSatellites: Bool
    var integrationMode: IntegrationMode
    var tapAction: TapAction
    var focusBundleIdentifier: String?
    var tapURL: String?
    var shortcutName: String?
    var isMuted: Bool
    var isPaused: Bool

    init(
        displayName: String? = nil,
        accentColor: AccentColor? = nil,
        glitchOnFailure: Bool = Defaults.glitchOnFailure,
        urgencyEscalation: Bool = Defaults.urgencyEscalation,
        subagentSatellites: Bool = Defaults.subagentSatellites,
        integrationMode: IntegrationMode = Defaults.integrationMode,
        tapAction: TapAction = Defaults.tapAction,
        focusBundleIdentifier: String? = nil,
        tapURL: String? = nil,
        shortcutName: String? = nil,
        isMuted: Bool = Defaults.isMuted,
        isPaused: Bool = Defaults.isPaused
    ) {
        self.displayName = displayName
        self.accentColor = accentColor
        self.glitchOnFailure = glitchOnFailure
        self.urgencyEscalation = urgencyEscalation
        self.subagentSatellites = subagentSatellites
        self.integrationMode = integrationMode
        self.tapAction = tapAction
        self.focusBundleIdentifier = focusBundleIdentifier
        self.tapURL = tapURL
        self.shortcutName = shortcutName
        self.isMuted = isMuted
        self.isPaused = isPaused
    }

    private enum CodingKeys: String, CodingKey {
        case displayName
        case accentColor
        case glitchOnFailure
        case urgencyEscalation
        case subagentSatellites
        case integrationMode
        case tapAction
        case focusBundleIdentifier
        case tapURL
        case shortcutName
        case isMuted
        case isPaused
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            displayName: try container.decodeIfPresent(String.self, forKey: .displayName),
            accentColor: try? container.decodeIfPresent(AccentColor.self, forKey: .accentColor),
            glitchOnFailure: try container.decodeIfPresent(Bool.self, forKey: .glitchOnFailure) ?? Defaults.glitchOnFailure,
            urgencyEscalation: try container.decodeIfPresent(Bool.self, forKey: .urgencyEscalation) ?? Defaults.urgencyEscalation,
            subagentSatellites: try container.decodeIfPresent(Bool.self, forKey: .subagentSatellites) ?? Defaults.subagentSatellites,
            integrationMode: container.decodeTolerantly(String.self, forKey: .integrationMode).flatMap(IntegrationMode.init(rawValue:))
                ?? Defaults.integrationMode,
            tapAction: container.decodeTolerantly(TapAction.self, forKey: .tapAction) ?? Defaults.tapAction,
            focusBundleIdentifier: container.decodeTolerantly(String.self, forKey: .focusBundleIdentifier),
            tapURL: container.decodeTolerantly(String.self, forKey: .tapURL),
            shortcutName: container.decodeTolerantly(String.self, forKey: .shortcutName),
            isMuted: container.decodeTolerantly(Bool.self, forKey: .isMuted) ?? Defaults.isMuted,
            isPaused: container.decodeTolerantly(Bool.self, forKey: .isPaused) ?? Defaults.isPaused
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(displayName, forKey: .displayName)
        try container.encodeIfPresent(accentColor, forKey: .accentColor)
        try container.encode(glitchOnFailure, forKey: .glitchOnFailure)
        try container.encode(urgencyEscalation, forKey: .urgencyEscalation)
        try container.encode(subagentSatellites, forKey: .subagentSatellites)
        try container.encode(integrationMode, forKey: .integrationMode)
        try container.encode(tapAction, forKey: .tapAction)
        try container.encodeIfPresent(focusBundleIdentifier, forKey: .focusBundleIdentifier)
        try container.encodeIfPresent(tapURL, forKey: .tapURL)
        try container.encodeIfPresent(shortcutName, forKey: .shortcutName)
        try container.encode(isMuted, forKey: .isMuted)
        try container.encode(isPaused, forKey: .isPaused)
    }

    func sanitized() -> AgentPreferences {
        var result = self
        result.displayName = PreferencesValidation.sanitizedDisplayName(displayName, maximumLength: Limits.displayNameLength)
        let bundle = focusBundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines)
        result.focusBundleIdentifier = bundle.flatMap { PreferencesValidation.isValidBundleIdentifier($0) ? $0 : nil }
        result.tapURL = PreferencesValidation.sanitizedTapURL(tapURL)
        result.shortcutName = PreferencesValidation.sanitizedShortcutName(shortcutName)
        return result
    }

    func resolvedFocusBundleIdentifier(for mascot: MascotKind) -> String? {
        focusBundleIdentifier ?? DefaultApps.bundleIdentifier(for: mascot)
    }

    mutating func resetTapSettings() {
        let standard = AgentPreferences()
        tapAction = standard.tapAction
        focusBundleIdentifier = standard.focusBundleIdentifier
        tapURL = standard.tapURL
        shortcutName = standard.shortcutName
        isMuted = standard.isMuted
        isPaused = standard.isPaused
    }

    func resettingAssistantSettings() -> AgentPreferences {
        var result = AgentPreferences()
        result.tapAction = tapAction
        result.focusBundleIdentifier = focusBundleIdentifier
        result.tapURL = tapURL
        result.shortcutName = shortcutName
        result.isMuted = isMuted
        result.isPaused = isPaused
        return result
    }
}
