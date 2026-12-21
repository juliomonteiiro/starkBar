import XCTest
@testable import StarkBarCore

final class AgentCatalogTests: XCTestCase {
    private let port: UInt16 = 53_777

    func testCatalogHasOneDefinitionPerMascotInDefaultOrder() {
        XCTAssertEqual(MascotKind.allCases, [.jarvis, .ultron, .friday, .edith, .vision])
        XCTAssertEqual(AgentCatalog.agents.map(\.mascot), MascotKind.allCases)
        XCTAssertEqual(AgentCatalog.hookSources, [.claudeCode, .cursor, .codex, .gemini, .copilot])
        XCTAssertEqual(AgentCatalog.agents.map(\.source), AgentCatalog.agents.map(\.mascot.source))
    }

    func testRoutesAndNamesAreUnique() {
        let routes = AgentCatalog.agents.map(\.route)
        XCTAssertEqual(Set(routes).count, routes.count)
        XCTAssertTrue(routes.allSatisfy { $0.hasPrefix("/v1/hooks/") })
        XCTAssertFalse(routes.contains(AgentCatalog.simulatorRoute))
        XCTAssertEqual(Set(AgentCatalog.agents.map(\.name)).count, AgentCatalog.agents.count)
        XCTAssertEqual(Set(AgentCatalog.agents.map(\.productName)).count, AgentCatalog.agents.count)
        XCTAssertEqual(AgentCatalog.agents.map(\.name), ["JARVIS", "ULTRON", "FRIDAY", "EDITH", "VISION"])
        XCTAssertEqual(
            AgentCatalog.agents.map(\.productName),
            ["Claude Code", "Cursor", "Codex CLI", "Gemini CLI", "Copilot CLI"]
        )
        XCTAssertEqual(AgentSource.allCases.filter(\.isAgent).map(\.displayName), ["CLAUDE", "CURSOR", "CODEX", "GEMINI", "COPILOT"])
    }

    func testLegacyRoutesAreUnchanged() {
        XCTAssertEqual(AgentCatalog.definition(for: .claudeCode)?.route, "/v1/hooks/claude")
        XCTAssertEqual(AgentCatalog.definition(for: .cursor)?.route, "/v1/hooks/cursor")
        XCTAssertEqual(AgentCatalog.source(forRoute: "/v1/events"), .simulator)
        XCTAssertNil(AgentCatalog.source(forRoute: "/v1/hooks/desconhecido"))
    }

    func testDeclaredVersionsAndMetadata() {
        XCTAssertEqual(AgentCatalog.definition(for: .jarvis).testedVersion, "2.1.353")
        XCTAssertEqual(AgentCatalog.definition(for: .ultron).testedVersion, "3.32.4")
        for definition in AgentCatalog.agents {
            XCTAssertFalse(definition.symbolName.isEmpty, definition.name)
            XCTAssertEqual(definition.isImplemented, definition.testedVersion != nil, definition.name)
            XCTAssertEqual(AgentCatalog.definition(for: definition.source)?.mascot, definition.mascot)
        }
        XCTAssertEqual(AgentCatalog.definition(for: .friday).testedVersion, HookEntryCatalog.codexTestedVersion)
        XCTAssertEqual(AgentCatalog.installableSources, AgentCatalog.agents.filter(\.isImplemented).map(\.source))
        XCTAssertTrue(AgentCatalog.installableSources.starts(with: [.claudeCode, .cursor, .codex]))
    }

    func testEveryAgentHasItsOwnPalette() throws {
        for mascot in MascotKind.allCases {
            XCTAssertEqual(
                "\(MascotPalette.satelliteColor(for: mascot))",
                "\(AgentCatalog.definition(for: mascot).palette.satellite)",
                "\(mascot)"
            )
        }
        let satellites = MascotKind.allCases.map { "\(MascotPalette.satelliteColor(for: $0))" }
        XCTAssertEqual(Set(satellites).count, MascotKind.allCases.count)
    }

    func testValidatorResolvesTheRouteOfEveryAgent() throws {
        for definition in AgentCatalog.agents {
            let route = try RequestValidator.validate(request(path: definition.route), port: port)
            guard case .hook(let hook) = route else {
                return XCTFail("esperava hook em \(definition.route)")
            }
            XCTAssertEqual(hook.source, definition.source)
        }
    }

    func testValidatorAnswers404ForUnknownRoutes() {
        for path in ["/v1/hooks/hal", "/v1/hooks/", "/v1/hooks/claude/extra", "/v1/hooks", "/"] {
            XCTAssertThrowsError(try RequestValidator.validate(request(path: path), port: port), path) {
                XCTAssertEqual($0 as? RequestValidationError, .unsupportedPath)
                XCTAssertEqual(($0 as? RequestValidationError)?.status, 404)
            }
        }
    }

    func testClaudeAndCursorParsersKeepTheirEventTables() throws {
        let claude = try HookEventParser.parse(source: .claudeCode, data: Data(#"{"hook_event_name":"PreToolUse","session_id":"a","tool_name":"Bash"}"#.utf8))
        XCTAssertEqual(claude.kind, .toolStarted)
        let cursor = try HookEventParser.parse(source: .cursor, data: Data(#"{"hook_event_name":"afterAgentThought","conversation_id":"b"}"#.utf8))
        XCTAssertEqual(cursor.kind, .thinkingTick)
        XCTAssertThrowsError(try HookEventParser.parse(source: .claudeCode, data: Data(#"{"hook_event_name":"afterAgentThought","session_id":"a"}"#.utf8)))
    }

    private var pendingSources: [AgentSource] {
        AgentCatalog.agents.filter { !$0.adapter.isImplemented }.map(\.source)
    }

    func testCodexIsImplementedAndTheCatalogSeparatesPendingFromInstallable() {
        XCTAssertTrue(AgentCatalog.adapter(for: .codex).isImplemented)
        XCTAssertFalse(pendingSources.contains(.codex))
        XCTAssertTrue(pendingSources.isEmpty)
        XCTAssertEqual(Set(pendingSources).union(AgentCatalog.installableSources), Set(AgentCatalog.hookSources))
        XCTAssertTrue(Set(pendingSources).isDisjoint(with: AgentCatalog.installableSources))
    }

    func testStubAdaptersDiscardThePayloadWithATypedError() {
        for source in pendingSources {
            let adapter = AgentCatalog.adapter(for: source)
            XCTAssertFalse(adapter.isImplemented, "\(source)")
            XCTAssertTrue(adapter.installedEvents.isEmpty)
            XCTAssertNil(adapter.eventKind(from: "Stop"))
            XCTAssertThrowsError(
                try HookEventParser.parse(source: source, data: Data(#"{"hook_event_name":"Stop","session_id":"a"}"#.utf8))
            ) {
                XCTAssertEqual($0 as? HookParseError, .adapterNotImplemented(source))
            }
        }
    }

    func testInstallerOfPendingAgentsFailsBeforeWritingAnything() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        for source in pendingSources {
            XCTAssertThrowsError(try manager.install(targets: [source])) {
                guard case HookConfigurationError.notSupportedYet = $0 else {
                    return XCTFail("erro inesperado \($0)")
                }
            }
            XCTAssertThrowsError(try manager.uninstall(targets: [source]))
            XCTAssertFalse(manager.status(for: source).isAvailable)
        }
        if let pending = pendingSources.first {
            XCTAssertThrowsError(try manager.install(targets: [.claudeCode, pending]))
            XCTAssertFalse(manager.claudeHooksInstalled())
            XCTAssertFalse(FileManager.default.fileExists(atPath: manager.claudeSettingsURL.path))
        }
    }

    func testPreviewListsEveryAgentButOnlySummarisesInstallableOnes() throws {
        let home = try TempHome.make(for: self)
        let preview = TempHome.makeManager(home: home).preview()
        XCTAssertEqual(preview.statuses.map(\.target), AgentCatalog.hookSources)
        XCTAssertEqual(preview.statuses.filter(\.isAvailable).map(\.target), AgentCatalog.installableSources)
        XCTAssertTrue(preview.summary.contains("Codex CLI"))
        for source in pendingSources {
            XCTAssertFalse(preview.summary.contains(AgentCatalog.productName(for: source)), "\(source)")
        }
    }

    private func request(path: String) -> HTTPRequest {
        HTTPRequest(
            method: "POST",
            path: path,
            headers: ["host": "127.0.0.1:53777", "content-type": "application/json", "x-starkbar-hook": "starkbar"],
            body: Data(#"{"hook_event_name":"stop"}"#.utf8)
        )
    }
}
