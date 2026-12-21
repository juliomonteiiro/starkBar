import Foundation

enum MascotKind: String, CaseIterable, Codable, Hashable, Sendable {
    case jarvis
    case ultron
    case friday
    case edith
    case vision

    var displayName: String {
        switch self {
        case .jarvis:
            return "JARVIS"
        case .ultron:
            return "ULTRON"
        case .friday:
            return "FRIDAY"
        case .edith:
            return "EDITH"
        case .vision:
            return "VISION"
        }
    }

    var source: AgentSource {
        switch self {
        case .jarvis:
            return .claudeCode
        case .ultron:
            return .cursor
        case .friday:
            return .codex
        case .edith:
            return .gemini
        case .vision:
            return .copilot
        }
    }

    static let introducedBeforeSchemaVersion4: [MascotKind] = [.jarvis, .ultron]

    static var introducedInSchemaVersion4: [MascotKind] {
        allCases.filter { !introducedBeforeSchemaVersion4.contains($0) }
    }
}
