import Foundation

struct TouchBarPreferences: Codable, Equatable, Sendable {
    enum Defaults {
        static let recoverySeconds: TimeInterval = 3
        static let recoveryEnabled = true
        static let showsIdleAgents = false
    }

    enum Limits {
        static let recoverySeconds: ClosedRange<TimeInterval> = 1...30
    }

    var recoverySeconds: TimeInterval
    var recoveryEnabled: Bool
    var showsIdleAgents: Bool

    init(
        recoverySeconds: TimeInterval = Defaults.recoverySeconds,
        recoveryEnabled: Bool = Defaults.recoveryEnabled,
        showsIdleAgents: Bool = Defaults.showsIdleAgents
    ) {
        self.recoverySeconds = recoverySeconds
        self.recoveryEnabled = recoveryEnabled
        self.showsIdleAgents = showsIdleAgents
    }

    private enum CodingKeys: String, CodingKey {
        case recoverySeconds
        case recoveryEnabled
        case showsIdleAgents
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            recoverySeconds: try container.decodeIfPresent(TimeInterval.self, forKey: .recoverySeconds) ?? Defaults.recoverySeconds,
            recoveryEnabled: try container.decodeIfPresent(Bool.self, forKey: .recoveryEnabled) ?? Defaults.recoveryEnabled,
            showsIdleAgents: try container.decodeIfPresent(Bool.self, forKey: .showsIdleAgents) ?? Defaults.showsIdleAgents
        )
    }

    var effectiveRecoverySeconds: TimeInterval? {
        recoveryEnabled ? recoverySeconds : nil
    }

    func sanitized() -> TouchBarPreferences {
        var result = self
        result.recoverySeconds = PreferencesValidation.clamp(
            recoverySeconds, to: Limits.recoverySeconds, nonFiniteFallback: Defaults.recoverySeconds
        )
        return result
    }
}
