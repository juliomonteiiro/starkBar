import Foundation

enum TapAction: String, Codable, CaseIterable, Sendable {
    case none
    case focusApp
    case openProject
    case openPreferences
    case openDiagnostics
    case copyStatus
    case toggleMute
    case togglePause
    case openURL
    case runShortcut

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = TapAction(rawValue: raw) ?? .none
    }

    var needsFocusApp: Bool {
        self == .focusApp || self == .openProject
    }
}

struct TapPreferences: Codable, Equatable, Sendable {
    enum Defaults {
        static let launchIfClosed = true
    }

    var launchIfClosed: Bool

    init(launchIfClosed: Bool = Defaults.launchIfClosed) {
        self.launchIfClosed = launchIfClosed
    }

    private enum CodingKeys: String, CodingKey {
        case launchIfClosed
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(launchIfClosed: try container.decodeIfPresent(Bool.self, forKey: .launchIfClosed) ?? Defaults.launchIfClosed)
    }

    static func isValid(bundleIdentifier: String) -> Bool {
        PreferencesValidation.isValidBundleIdentifier(bundleIdentifier)
    }

    func sanitized() -> TapPreferences {
        self
    }
}

struct LegacyTapPreferences: Decodable, Equatable, Sendable {
    static let formerDefaultBundleIdentifier = "com.microsoft.VSCode"

    var action: TapAction
    var focusBundleIdentifier: String

    private enum CodingKeys: String, CodingKey {
        case action
        case focusBundleIdentifier
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        action = (try? container.decodeIfPresent(TapAction.self, forKey: .action)) ?? .none
        let stored = (try? container.decodeIfPresent(String.self, forKey: .focusBundleIdentifier)) ?? nil
        let trimmed = stored?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        focusBundleIdentifier = PreferencesValidation.isValidBundleIdentifier(trimmed) ? trimmed : Self.formerDefaultBundleIdentifier
    }
}
