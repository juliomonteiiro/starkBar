import Foundation

enum AgentSource: String, CaseIterable, Codable, Hashable, Sendable {
    case claudeCode = "claude"
    case cursor = "cursor"
    case codex = "codex"
    case gemini = "gemini"
    case copilot = "copilot"
    case simulator = "simulator"

    var displayName: String {
        switch self {
        case .claudeCode:
            return "CLAUDE"
        case .cursor:
            return "CURSOR"
        case .codex:
            return "CODEX"
        case .gemini:
            return "GEMINI"
        case .copilot:
            return "COPILOT"
        case .simulator:
            return "SIM"
        }
    }

    var mascot: MascotKind {
        switch self {
        case .claudeCode, .simulator:
            return .jarvis
        case .cursor:
            return .ultron
        case .codex:
            return .friday
        case .gemini:
            return .edith
        case .copilot:
            return .vision
        }
    }

    var isAgent: Bool {
        self != .simulator
    }
}
