import Foundation
@testable import StarkBarCore

enum DiagnosticsFactory {
    static let home = "/Users/tester"

    struct Setup {
        var hardware = true
        var touchBarServer = true
        var controlStrip = true
        var publicAPI = true
        var presentationMode: PresentationMode = .appWithControlStrip
        var frameworkLoadable = true
        var selectorsPresent = true
        var globalActive = true
        var serverState: LocalHTTPServerState = .running
        var claudeInstalled = true
        var cursorInstalled = true
        var claudeOutdated = false
        var cursorOutdated = false
        var sip: Bool? = true
        var lanes = AgentLane.allInactive
        var sessions: [AgentSession] = []
        var events: [RecentEvent] = []
        var names: AgentNames = .standard
        var presentation: PresentationResolution?
        var barSelection: LaneSelection?
        var stats = StatsDiagnostics()
    }

    static func input(_ change: (inout Setup) -> Void = { _ in }) -> DiagnosticsInput {
        var setup = Setup()
        change(&setup)
        return DiagnosticsInput(
            environment: EnvironmentSnapshot(
                architecture: "x86_64",
                modelIdentifier: "MacBookPro15,2",
                processorName: "Intel Core i7",
                memoryBytes: 16 * 1_073_741_824,
                macOSVersion: "14.8",
                macOSBuild: "23J1",
                sipEnabled: setup.sip,
                processIdentifiers: [:]
            ),
            availability: TouchBarAvailabilityReport(
                hardwarePresent: setup.hardware,
                touchBarServerRunning: setup.touchBarServer,
                controlStripRunning: setup.controlStrip,
                publicAPIAvailable: setup.publicAPI,
                appIsActive: false,
                touchBarVisible: false,
                presentationMode: setup.presentationMode
            ),
            privateAPI: PrivateAPIProbeResult(
                frameworkPath: "/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation",
                frameworkLoadable: setup.frameworkLoadable,
                loadError: nil,
                appKitSelectors: PrivateTouchBarSelectors.probed.map { PrivateSelectorProbe(name: $0, present: setup.selectorsPresent) }
            ),
            foregroundAppName: "Cursor",
            globalIntegrationActive: setup.globalActive,
            serverPort: 53_333,
            serverState: setup.serverState,
            lastEvent: "nenhum",
            snapshot: SessionSnapshot(sessions: setup.sessions, lanes: setup.lanes),
            hooks: pendingAgents(after: HookInstallPreview(
                claudeSettingsPath: "\(home)/.claude/settings.json",
                cursorHooksPath: "\(home)/.cursor/hooks.json",
                cursorScriptPath: "\(home)/Library/Application Support/StarkBar/forward.sh",
                claudeAlreadyInstalled: setup.claudeInstalled,
                cursorAlreadyInstalled: setup.cursorInstalled,
                claudeOutdated: setup.claudeOutdated,
                cursorOutdated: setup.cursorOutdated,
                summary: ""
            )),
            names: setup.names,
            recentEvents: setup.events,
            homeDirectory: home,
            timeZone: TimeZone(identifier: "UTC") ?? .current,
            presentation: setup.presentation,
            barSelection: setup.barSelection,
            stats: setup.stats
        )
    }

    static func model(_ change: (inout Setup) -> Void = { _ in }) -> DiagnosticsViewModel {
        DiagnosticsViewModel(input: input(change), memoryFormatter: { "\($0 / 1_073_741_824) GB" })
    }

    static func session(_ id: String, source: AgentSource = .claudeCode, state: AssistantState = .working) -> AgentSession {
        AgentSession(source: source, sessionID: id, state: state, lastActivityAt: EventFactory.epoch)
    }

    static func events(_ count: Int, source: AgentSource = .claudeCode) -> [RecentEvent] {
        var log = RecentEventLog()
        for index in 0..<count {
            log.record(EventFactory.make(
                index.isMultiple(of: 2) ? .toolStarted : .toolFinished,
                at: EventFactory.epoch.addingTimeInterval(Double(index)),
                session: "session-\(index)-abcdefgh",
                source: index.isMultiple(of: 3) ? .cursor : source,
                tool: "Bash"
            ))
        }
        return log.newestFirst
    }

    static func content(
        preferences: StarkBarPreferences = .standard,
        _ change: (inout Setup) -> Void = { _ in }
    ) -> DiagnosticsContent {
        let input = input(change)
        return DiagnosticsContent(
            report: DiagnosticsReportBuilder.build(input, memoryFormatter: { "\($0 / 1_073_741_824) GB" }),
            viewModel: DiagnosticsViewModel(input: input, memoryFormatter: { "\($0 / 1_073_741_824) GB" }),
            lanes: input.snapshot.lanes,
            names: input.names,
            preferences: preferences,
            events: input.recentEvents,
            timeZone: input.timeZone
        )
    }

    private static func pendingAgents(after preview: HookInstallPreview) -> HookInstallPreview {
        var result = preview
        for source in AgentCatalog.hookSources where result.status(for: source) == nil {
            result.statuses.append(HookTargetStatus(
                target: source, isInstalled: false, isOutdated: false, configurationPath: "", forwarderPath: nil,
                installedForwarderVersion: nil, bundledForwarderVersion: nil, isAvailable: false
            ))
        }
        return result
    }
}
