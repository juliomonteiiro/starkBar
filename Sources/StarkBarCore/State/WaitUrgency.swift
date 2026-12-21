import Foundation

enum WaitUrgency: Int, Comparable, CaseIterable, Sendable {
    case calm
    case attention
    case urgent

    static func < (lhs: WaitUrgency, rhs: WaitUrgency) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

struct WaitUrgencyThresholds: Equatable, Sendable {
    var attentionAfter: TimeInterval
    var urgentAfter: TimeInterval

    static let standard = WaitUrgencyThresholds(
        attentionAfter: StarkBarPreferences.Defaults.attentionAfterSeconds,
        urgentAfter: StarkBarPreferences.Defaults.urgentAfterSeconds
    )

    func level(forWaited seconds: TimeInterval) -> WaitUrgency {
        if seconds >= urgentAfter {
            return .urgent
        }
        if seconds >= attentionAfter {
            return .attention
        }
        return .calm
    }

    func secondsUntilNextLevel(afterWaiting seconds: TimeInterval) -> TimeInterval? {
        switch level(forWaited: seconds) {
        case .calm:
            return attentionAfter - seconds
        case .attention:
            return urgentAfter - seconds
        case .urgent:
            return nil
        }
    }
}
