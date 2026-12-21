import Foundation

extension DiagnosticsViewModel {
    enum RowID {
        static let hardware = "touchBar.hardware"
        static let touchBarServer = "touchBar.server"
        static let controlStrip = "touchBar.controlStrip"
        static let presentationMode = "touchBar.presentationMode"
        static let publicAPI = "touchBar.publicAPI"
        static let globalPresentation = "touchBar.global"
        static let foregroundApp = "touchBar.foreground"
        static let activeSurface = "touchBar.activeSurface"
        static let serverState = "server.state"
        static let serverPort = "server.port"
        static let lastEvent = "server.lastEvent"
        static let claudeHooks = hooks(for: .claudeCode)
        static let cursorHooks = hooks(for: .cursor)
        static let claudeFile = configurationFile(for: .claudeCode)
        static let cursorFile = configurationFile(for: .cursor)

        static func integration(for source: AgentSource) -> String {
            "hooks.\(source.rawValue).integration"
        }

        static func trust(for source: AgentSource) -> String {
            "hooks.\(source.rawValue).trust"
        }

        static func hooks(for source: AgentSource) -> String {
            "hooks.\(source.rawValue)"
        }

        static func configurationFile(for source: AgentSource) -> String {
            "hooks.\(source.rawValue)File"
        }
        static let architecture = "environment.architecture"
        static let model = "environment.model"
        static let processor = "environment.processor"
        static let memory = "environment.memory"
        static let macOS = "environment.macOS"
        static let sip = "environment.sip"
        static let sessionCount = "sessions.count"
        static let sessionLanePrefix = "sessions.lane."
        static let sessionItemPrefix = "sessions.item."
        static let sessionOverflow = "sessions.overflow"
        static let barSummary = "sessions.bar"
        static let barAgentPrefix = "sessions.bar."
    }

    static let maximumListedSessions = 6

    private typealias Text = Strings.Diagnostics

    static func touchBarCard(_ input: DiagnosticsInput) -> Card {
        let availability = input.availability
        let canPresentGlobally = input.privateAPI.frameworkLoadable && input.privateAPI.requiredSelectorsPresent
        var rows = [
            hardwareRow(availability),
            touchBarServerRow(availability),
            controlStripRow(availability),
            presentationModeRow(availability),
            publicAPIRow(availability),
            globalPresentationRow(input, canPresentGlobally: canPresentGlobally),
            Row(
                id: RowID.foregroundApp,
                label: Text.foregroundApp,
                value: input.foregroundAppName ?? Text.Value.notVerified
            )
        ]
        if let presentation = input.presentation {
            rows.append(activeSurfaceRow(presentation))
        }
        return Card(id: .touchBar, title: Text.touchBarSection, symbols: ["touchbar", "rectangle.3.group"], rows: rows)
    }

    static func serverCard(_ input: DiagnosticsInput) -> Card {
        let rows = [
            serverStateRow(input.serverState),
            Row(id: RowID.serverPort, label: Text.port, value: "127.0.0.1:\(input.serverPort)"),
            Row(id: RowID.lastEvent, label: Text.lastEvent, value: input.lastEvent)
        ]
        return Card(id: .server, title: Text.serverSection, symbols: ["server.rack", "network"], rows: rows)
    }

    static func hooksCard(_ input: DiagnosticsInput) -> Card {
        let statuses = AgentCatalog.hookSources.compactMap { input.hooks.status(for: $0) }
        let anyInstalled = statuses.contains(where: \.isInstalled)
        let summaries = Dictionary(uniqueKeysWithValues: input.integrations.map { ($0.source, $0) })
        var rows = statuses.map { status -> Row in
            let name = Strings.Hooks.name(for: status.target)
            if let summary = summaries[status.target], summary.mode == .manual || summary.mode == .ideExtension {
                return Row(
                    id: RowID.hooks(for: status.target), label: name, value: summary.badge,
                    status: .unknown, badge: summary.badge
                )
            }
            if let summary = summaries[status.target], summary.mode == .alternativeCommand, summary.isInstalled, !summary.isOutdated {
                return Row(id: RowID.hooks(for: status.target), label: name, value: summary.badge, status: .ok)
            }
            return hookRow(
                id: RowID.hooks(for: status.target), name: name, status: status,
                eventCount: AgentCatalog.adapter(for: status.target).installedEvents.count, anyAgentInstalled: anyInstalled
            )
        }
        for source in AgentCatalog.hookSources {
            guard let summary = summaries[source], summary.isAvailable else {
                continue
            }
            rows.append(Row(
                id: RowID.integration(for: source),
                label: Text.Label.integration(of: summary.name),
                value: Text.Value.integration(modeName: summary.modeName, route: summary.route, version: summary.testedVersion)
            ))
            if let trust = summary.trustNotice {
                rows.append(Row(
                    id: RowID.trust(for: source),
                    label: Text.Label.trust(of: summary.name),
                    value: trust,
                    status: .attention,
                    badge: Text.Value.trustBadge
                ))
            }
        }
        rows += statuses.filter(\.isAvailable).map { status in
            Row(
                id: RowID.configurationFile(for: status.target),
                label: Text.Label.configuration(of: Strings.Hooks.name(for: status.target)),
                value: DiagnosticsFormat.displayPath(status.configurationPath, home: input.homeDirectory)
            )
        }
        return Card(id: .hooks, title: Text.hooksSection, symbols: ["link"], rows: rows)
    }

    static func environmentCard(_ input: DiagnosticsInput, memoryFormatter: (UInt64) -> String) -> Card {
        let environment = input.environment
        let rows = [
            Row(id: RowID.architecture, label: Text.architecture, value: environment.architecture),
            Row(id: RowID.model, label: Text.model, value: environment.modelIdentifier),
            Row(id: RowID.processor, label: Text.processor, value: environment.processorName),
            Row(id: RowID.memory, label: Text.memory, value: memoryFormatter(environment.memoryBytes)),
            Row(id: RowID.macOS, label: Text.macOS, value: "\(environment.macOSVersion) (\(environment.macOSBuild))"),
            sipRow(environment.sipEnabled)
        ]
        return Card(id: .environment, title: Text.environmentSection, symbols: ["desktopcomputer", "macbook"], rows: rows)
    }

    static func sessionsCard(_ input: DiagnosticsInput) -> Card {
        let sessions = input.snapshot.sessions
        var rows = [
            Row(
                id: RowID.sessionCount,
                label: Text.Label.sessionsRegistered,
                value: sessions.isEmpty ? Text.Value.noSessions : String(sessions.count)
            )
        ]
        rows += input.snapshot.lanes.map { lane in
            Row(
                id: RowID.sessionLanePrefix + lane.mascot.rawValue,
                label: input.names.name(for: lane.mascot),
                value: Strings.AgentStates.title(lane.state)
            )
        }
        rows += barSelectionRows(input)
        rows += sessions.prefix(maximumListedSessions).enumerated().map { index, session in
            Row(
                id: RowID.sessionItemPrefix + String(index),
                label: "\(input.names.name(for: session.source.mascot)) · \(DiagnosticsFormat.abbreviatedSessionID(session.sessionID))",
                value: Strings.AgentStates.title(session.state)
            )
        }
        if sessions.count > maximumListedSessions {
            rows.append(Row(
                id: RowID.sessionOverflow,
                label: Text.Label.sessionsShown,
                value: Text.Value.otherSessions(sessions.count - maximumListedSessions)
            ))
        }
        return Card(id: .sessions, title: Text.sessionsCard, symbols: ["person.2", "person.crop.circle"], rows: rows)
    }

    static func barSelectionRows(_ input: DiagnosticsInput) -> [Row] {
        guard let selection = input.barSelection else {
            return []
        }
        let total = selection.shown.count + selection.hidden.count
        let layout = BarSlotLayout.make(forCount: selection.shown.count)
        let slots = layout.isCompressed ? Strings.BarSelection.compressedSlots : Strings.BarSelection.normalSlots
        var rows = [
            Row(
                id: RowID.barSummary,
                label: Strings.BarSelection.summaryLabel,
                value: Strings.BarSelection.summary(
                    shown: selection.shown.count,
                    total: total,
                    mode: Strings.BarSelection.modeText(selection.policy),
                    slots: slots
                )
            )
        ]
        for entry in selection.shown {
            rows.append(Row(
                id: RowID.barAgentPrefix + entry.mascot.rawValue,
                label: Strings.BarSelection.rowLabel(name: input.names.name(for: entry.mascot)),
                value: Strings.BarSelection.shownText(entry.reason)
            ))
        }
        for entry in selection.hidden {
            rows.append(Row(
                id: RowID.barAgentPrefix + entry.mascot.rawValue,
                label: Strings.BarSelection.rowLabel(name: input.names.name(for: entry.mascot)),
                value: Strings.BarSelection.hiddenText(entry.reason)
            ))
        }
        return rows
    }

    private static func activeSurfaceRow(_ presentation: PresentationResolution) -> Row {
        Row(
            id: RowID.activeSurface,
            label: Strings.Presentation.Diagnostics.activeSurfaceLabel,
            value: Strings.Presentation.Diagnostics.activeSurfaceValue(presentation),
            status: .ok,
            badge: presentation.fellBackFromTouchBar ? Strings.Presentation.Diagnostics.fallbackBadge : nil
        )
    }

    private static func hardwareRow(_ availability: TouchBarAvailabilityReport) -> Row {
        problemRow(
            id: RowID.hardware, label: Text.hardware,
            isHealthy: availability.hardwarePresent,
            healthy: Text.Value.detected, unhealthy: Text.Value.notDetected,
            problem: .error, issue: .hardwareMissing, cause: Text.Cause.hardwareMissing, action: Text.Action.hardwareMissing
        )
    }

    private static func touchBarServerRow(_ availability: TouchBarAvailabilityReport) -> Row {
        guard availability.hardwarePresent else {
            return Row(
                id: RowID.touchBarServer,
                label: Text.touchBarServer,
                value: availability.touchBarServerRunning ? Text.Value.running : Text.Value.stopped,
                status: .unknown
            )
        }
        return problemRow(
            id: RowID.touchBarServer, label: Text.touchBarServer,
            isHealthy: availability.touchBarServerRunning,
            healthy: Text.Value.running, unhealthy: Text.Value.stopped,
            problem: .error, issue: .touchBarServerDown, cause: Text.Cause.touchBarServerDown, action: Text.Action.touchBarServerDown
        )
    }

    private static func controlStripRow(_ availability: TouchBarAvailabilityReport) -> Row {
        guard availability.hardwarePresent, availability.touchBarServerRunning else {
            return Row(
                id: RowID.controlStrip,
                label: Text.controlStrip,
                value: availability.controlStripRunning ? Text.Value.active : Text.Value.inactive,
                status: .unknown
            )
        }
        return problemRow(
            id: RowID.controlStrip, label: Text.controlStrip,
            isHealthy: availability.controlStripRunning,
            healthy: Text.Value.active, unhealthy: Text.Value.inactive,
            problem: .attention, issue: .controlStripDown, cause: Text.Cause.controlStripDown, action: Text.Action.controlStripDown
        )
    }

    private static func presentationModeRow(_ availability: TouchBarAvailabilityReport) -> Row {
        let mode = availability.presentationMode
        switch mode {
        case .appWithControlStrip:
            return Row(id: RowID.presentationMode, label: Text.presentationMode, value: mode.displayText, status: .ok)
        case .notVerified:
            return Row(id: RowID.presentationMode, label: Text.presentationMode, value: mode.displayText, status: .unknown)
        case .app, .fullControlStrip, .functionKeys, .other:
            return Row(
                id: RowID.presentationMode, label: Text.presentationMode, value: mode.displayText, status: .attention,
                cause: Text.Cause.presentationMode, action: Text.Action.presentationMode, issue: .presentationMode
            )
        }
    }

    private static func publicAPIRow(_ availability: TouchBarAvailabilityReport) -> Row {
        problemRow(
            id: RowID.publicAPI, label: Text.Label.publicAPI,
            isHealthy: availability.publicAPIAvailable,
            healthy: Text.Value.available, unhealthy: Text.Value.unavailable,
            problem: .error, issue: .publicAPIMissing, cause: Text.Cause.publicAPIMissing, action: Text.Action.publicAPIMissing
        )
    }

    private static func globalPresentationRow(_ input: DiagnosticsInput, canPresentGlobally: Bool) -> Row {
        let label = Text.Label.globalPresentation
        guard canPresentGlobally else {
            return Row(
                id: RowID.globalPresentation, label: label, value: Text.Value.unavailable, status: .error,
                cause: Text.Cause.globalUnavailable, action: Text.Action.globalUnavailable, issue: .globalUnavailable
            )
        }
        if input.globalIntegrationActive {
            return Row(id: RowID.globalPresentation, label: label, value: Text.Value.presenting, status: .ok)
        }
        if input.hasVisibleLane {
            return Row(
                id: RowID.globalPresentation, label: label, value: Text.Value.offScreen, status: .attention,
                cause: Text.Cause.globalOffScreen, action: Text.Action.globalOffScreen, issue: .globalOffScreen
            )
        }
        return Row(id: RowID.globalPresentation, label: label, value: Text.Value.standingBy, status: .ok)
    }

    private static func serverStateRow(_ state: LocalHTTPServerState) -> Row {
        let label = Text.state
        switch state {
        case .running:
            return Row(id: RowID.serverState, label: label, value: Text.Value.active, status: .ok)
        case .starting:
            return Row(id: RowID.serverState, label: label, value: Text.Value.starting, status: .unknown)
        case .stopped:
            return Row(
                id: RowID.serverState, label: label, value: Text.Value.stopped, status: .attention,
                cause: Text.Cause.serverStopped, action: Text.Action.serverStopped, issue: .serverStopped
            )
        case .failed(let reason):
            return Row(
                id: RowID.serverState, label: label, value: Text.Value.failed(reason: reason), status: .error, badge: Text.Value.failedBadge,
                cause: Text.Cause.serverFailed, action: Text.Action.serverFailed, issue: .serverFailed
            )
        }
    }

    private static func hookRow(
        id: String, name: String, status: HookTargetStatus, eventCount: Int, anyAgentInstalled: Bool
    ) -> Row {
        guard status.isAvailable else {
            return Row(id: id, label: name, value: Strings.Agents.unavailable, status: .unknown, badge: Strings.Agents.unavailable)
        }
        let installed = status.isInstalled
        if status.isOutdated {
            return Row(
                id: id, label: name, value: Text.Value.outdated, status: .attention, badge: Text.Value.outdated,
                cause: Text.Cause.hooksOutdated, action: Text.Action.hooksReinstall, issue: .hooksOutdated
            )
        }
        if installed {
            return Row(id: id, label: name, value: Text.Value.installed(eventCount: eventCount), status: .ok)
        }
        if anyAgentInstalled {
            return Row(id: id, label: name, value: Text.Value.notInstalled, status: .unknown, badge: Text.Value.notInstalled)
        }
        return Row(
            id: id, label: name, value: Text.Value.notInstalled, status: .attention, badge: Text.Value.notInstalled,
            cause: Text.Cause.hooksMissing, action: Text.Action.hooksInstall, issue: .hooksMissing
        )
    }

    private static func sipRow(_ enabled: Bool?) -> Row {
        let value = DiagnosticsFormat.capitalizingFirstLetter(DiagnosticsFormat.sipDescription(enabled))
        switch enabled {
        case true:
            return Row(id: RowID.sip, label: Text.sip, value: value, status: .ok)
        case false:
            return Row(
                id: RowID.sip, label: Text.sip, value: value, status: .attention, badge: Text.Value.disabled,
                cause: Text.Cause.sipDisabled, action: Text.Action.sipDisabled, issue: .sipDisabled
            )
        case nil:
            return Row(id: RowID.sip, label: Text.sip, value: value, status: .unknown)
        }
    }

    private static func problemRow(
        id: String, label: String, isHealthy: Bool, healthy: String, unhealthy: String,
        problem: Status, issue: Issue, cause: String, action: String
    ) -> Row {
        guard !isHealthy else {
            return Row(id: id, label: label, value: healthy, status: .ok)
        }
        return Row(id: id, label: label, value: unhealthy, status: problem, cause: cause, action: action, issue: issue)
    }
}
