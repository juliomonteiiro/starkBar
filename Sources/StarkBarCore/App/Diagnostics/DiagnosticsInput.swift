import Foundation

struct DiagnosticsInput {
    var environment: EnvironmentSnapshot
    var availability: TouchBarAvailabilityReport
    var privateAPI: PrivateAPIProbeResult
    var foregroundAppName: String?
    var globalIntegrationActive: Bool
    var serverPort: UInt16
    var serverState: LocalHTTPServerState
    var lastEvent: String
    var snapshot: SessionSnapshot
    var hooks: HookInstallPreview
    var integrations: [IntegrationSummary] = []
    var names: AgentNames = .standard
    var recentEvents: [RecentEvent] = []
    var homeDirectory: String = NSHomeDirectory()
    var timeZone: TimeZone = .current
    var presentation: PresentationResolution?
    var barSelection: LaneSelection?
    var stats = StatsDiagnostics()

    var hasVisibleLane: Bool {
        snapshot.lanes.contains { $0.state.isVisibleOnTouchBar }
    }
}

struct StatsDiagnostics: Equatable, Sendable {
    var preferences = StatsPreferences()
    var snapshot = MetricsSnapshot.empty(at: Date(timeIntervalSince1970: 0))
    var status = MetricsRuntimeStatus()
}
