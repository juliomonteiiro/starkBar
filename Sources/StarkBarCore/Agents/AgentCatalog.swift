import Foundation

enum AgentCatalog {
    static let simulatorRoute = "/v1/events"
    static let routePrefix = "/v1/hooks/"

    private static let claudeCode = AgentDefinition(
        source: .claudeCode,
        mascot: .jarvis,
        productName: "Claude Code",
        route: routePrefix + AgentSource.claudeCode.rawValue,
        testedVersion: "2.1.353",
        palette: .jarvis,
        symbolName: "terminal",
        adapter: ClaudeCodeAdapter()
    )

    private static let cursor = AgentDefinition(
        source: .cursor,
        mascot: .ultron,
        productName: "Cursor",
        route: routePrefix + AgentSource.cursor.rawValue,
        testedVersion: "3.32.4",
        palette: .ultron,
        symbolName: "cursorarrow.rays",
        adapter: CursorAdapter()
    )

    private static let codex = AgentDefinition(
        source: .codex,
        mascot: .friday,
        productName: "Codex CLI",
        route: routePrefix + AgentSource.codex.rawValue,
        testedVersion: HookEntryCatalog.codexTestedVersion,
        palette: .friday,
        symbolName: "chevron.left.forwardslash.chevron.right",
        adapter: CodexAdapter()
    )

    private static let gemini = AgentDefinition(
        source: .gemini,
        mascot: .edith,
        productName: "Gemini CLI",
        route: routePrefix + AgentSource.gemini.rawValue,
        testedVersion: GeminiAdapter.testedVersion,
        palette: .edith,
        symbolName: "sparkles",
        adapter: GeminiAdapter()
    )

    private static let copilot = AgentDefinition(
        source: .copilot,
        mascot: .vision,
        productName: "Copilot CLI",
        route: routePrefix + AgentSource.copilot.rawValue,
        testedVersion: CopilotAdapter.testedVersion,
        palette: .vision,
        symbolName: "eye",
        adapter: CopilotAdapter()
    )

    static let agents: [AgentDefinition] = MascotKind.allCases.map(definition(for:))

    static func definition(for mascot: MascotKind) -> AgentDefinition {
        switch mascot {
        case .jarvis:
            return claudeCode
        case .ultron:
            return cursor
        case .friday:
            return codex
        case .edith:
            return gemini
        case .vision:
            return copilot
        }
    }

    static func definition(for source: AgentSource) -> AgentDefinition? {
        source.isAgent ? definition(for: source.mascot) : nil
    }

    static func adapter(for source: AgentSource) -> any AgentAdapter {
        switch source {
        case .claudeCode:
            return claudeCode.adapter
        case .cursor:
            return cursor.adapter
        case .codex:
            return codex.adapter
        case .gemini:
            return gemini.adapter
        case .copilot:
            return copilot.adapter
        case .simulator:
            return SimulatorAdapter()
        }
    }

    static var hookSources: [AgentSource] {
        agents.map(\.source)
    }

    static var installableSources: [AgentSource] {
        agents.filter(\.isImplemented).map(\.source)
    }

    static var installableSourceSet: Set<AgentSource> {
        Set(installableSources)
    }

    static func productName(for source: AgentSource) -> String {
        definition(for: source)?.productName ?? source.displayName
    }

    static func source(forRoute path: String) -> AgentSource? {
        if path == simulatorRoute {
            return .simulator
        }
        return agents.first { $0.route == path }?.source
    }
}
