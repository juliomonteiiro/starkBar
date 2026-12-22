import Foundation

enum DiagnosticsReportBuilder {
    private typealias Text = Strings.Diagnostics

    static func build(_ input: DiagnosticsInput, memoryFormatter: (UInt64) -> String = DiagnosticsFormat.formatMemory) -> String {
        let model = DiagnosticsViewModel(input: input, memoryFormatter: memoryFormatter)
        var lines = overviewLines(model)
        lines += [""] + problemLines(model)
        lines += [compatibilityReport(for: input).renderText(), ""]
        lines += environmentLines(model)
        lines += [""] + statsLines(model)
        lines += [""] + touchBarLines(input)
        lines += presentationLines(input)
        lines += [""] + serverLines(input)
        lines += [""] + hookLines(input.hooks, integrations: input.integrations)
        lines += [""] + eventLines(input)
        lines += ["", Text.reportFooter]
        return DiagnosticsFormat.redactingPersonalPaths(in: lines.joined(separator: "\n"), home: input.homeDirectory)
    }

    static func touchBarLines(
        for availability: TouchBarAvailabilityReport,
        foregroundAppName: String? = nil,
        globalIntegrationActive: Bool = false
    ) -> [String] {
        let header = [
            Text.touchBarSection,
            Text.line(Text.summary, availability.summary)
        ] + availability.notes.map { "- \($0)" }
        return header + [
            Text.line(Text.hardware, Text.presentAbsent(availability.hardwarePresent)),
            Text.line(Text.touchBarServer, Text.activeInactive(availability.touchBarServerRunning)),
            Text.line(Text.controlStrip, Text.activeInactive(availability.controlStripRunning)),
            Text.line(Text.appActive, Text.yesNo(availability.appIsActive)),
            Text.line(Text.touchBarVisible, Text.yesNo(availability.touchBarVisible)),
            Text.line(Text.presentationMode, availability.presentationMode.displayText),
            Text.line(Text.foregroundApp, foregroundAppName ?? Text.notVerified),
            Text.line(Text.globalPresenting, Text.yesNo(globalIntegrationActive))
        ]
    }

    private static func overviewLines(_ model: DiagnosticsViewModel) -> [String] {
        let banner = model.banner
        return [
            Strings.appName + " — " + Text.overviewTitle,
            Text.line(banner.status.title, banner.headline)
        ]
    }

    private static func problemLines(_ model: DiagnosticsViewModel) -> [String] {
        let problems = model.cards.flatMap { card in
            card.rows.filter { $0.status?.isProblem == true }.map { (card: card, row: $0) }
        }
        guard !problems.isEmpty else {
            return []
        }
        var lines = [Text.problemsSection]
        for (card, row) in problems {
            let status = row.status?.title ?? ""
            lines.append("- [\(status)] \(card.title) · \(Text.line(row.label, row.value))")
            if let cause = row.cause {
                lines.append("  \(Text.line(Text.probableCause, cause))")
            }
            if let action = row.action {
                lines.append("  \(Text.line(Text.suggestedAction, action))")
            }
        }
        return lines + [""]
    }

    private static func compatibilityReport(for input: DiagnosticsInput) -> CompatibilityReport {
        CompatibilityEvaluator.evaluate(
            architecture: input.environment.architecture,
            modelIdentifier: input.environment.modelIdentifier,
            touchBarHardwarePresent: input.availability.hardwarePresent,
            touchBarServerRunning: input.availability.touchBarServerRunning,
            publicAPIAvailable: input.availability.publicAPIAvailable,
            dfrFoundationLoadable: input.privateAPI.frameworkLoadable,
            privateSelectorsPresent: input.privateAPI.requiredSelectorsPresent,
            globalIntegrationEstablished: input.globalIntegrationActive
        )
    }

    private static func environmentLines(_ model: DiagnosticsViewModel) -> [String] {
        [Text.environmentSection] + (model.card(.environment)?.rows ?? []).map { Text.line($0.label, $0.value) }
    }

    private static func statsLines(_ model: DiagnosticsViewModel) -> [String] {
        [Strings.Stats.Diagnostics.card] + (model.card(.stats)?.rows ?? []).map { Text.line($0.label, $0.value) }
    }

    private static func touchBarLines(_ input: DiagnosticsInput) -> [String] {
        touchBarLines(
            for: input.availability,
            foregroundAppName: input.foregroundAppName,
            globalIntegrationActive: input.globalIntegrationActive
        )
    }

    private static func presentationLines(_ input: DiagnosticsInput) -> [String] {
        guard let presentation = input.presentation else {
            return []
        }
        return [
            "",
            Strings.Presentation.section,
            Text.line(Strings.Presentation.Diagnostics.requestedSurfaceLabel, Strings.Presentation.Diagnostics.requestedSurfaceValue(presentation)),
            Text.line(Strings.Presentation.Diagnostics.activeSurfaceLabel, Strings.Presentation.Diagnostics.activeSurfaceValue(presentation))
        ]
    }

    private static func serverLines(_ input: DiagnosticsInput) -> [String] {
        var lines = [
            Text.serverSection,
            Text.line(Text.port, "127.0.0.1:\(input.serverPort)"),
            Text.line(Text.state, DiagnosticsFormat.serverStateDescription(input.serverState)),
            Text.line(Text.lastEvent, input.lastEvent)
        ]
        lines += input.snapshot.lanes.map { Text.line(input.names.name(for: $0.mascot), Strings.AgentStates.title($0.state)) }
        lines += DiagnosticsViewModel.barSelectionRows(input).map { Text.line($0.label, $0.value) }
        lines.append(Text.line(Text.sessions, String(input.snapshot.sessions.count)))
        lines += input.snapshot.sessions.map {
            "- \($0.source.displayName) \(DiagnosticsFormat.abbreviatedSessionID($0.sessionID)) \(Strings.AgentStates.title($0.state))"
        }
        return lines
    }

    private static func hookLines(_ hooks: HookInstallPreview, integrations: [IntegrationSummary]) -> [String] {
        var lines = [Text.hooksSection]
        lines += AgentCatalog.hookSources.compactMap { hooks.status(for: $0) }.map { status in
            let name = Strings.Hooks.name(for: status.target)
            guard status.isAvailable else {
                return Text.line(name, Strings.Agents.unavailable.lowercased())
            }
            return Text.line(name, hookState(installed: status.isInstalled, outdated: status.isOutdated))
        }
        for summary in integrations where summary.isAvailable {
            lines.append("- " + Text.line(
                Text.Label.integration(of: summary.name),
                Text.Value.integration(modeName: summary.modeName, route: summary.route, version: summary.testedVersion)
            ))
            if let trust = summary.trustNotice {
                lines.append("  " + Text.line(Text.Label.trust(of: summary.name), trust))
            }
        }
        if hooks.needsReinstall {
            lines.append(Text.outdatedInstall)
        }
        lines.append(Text.installNote)
        return lines
    }

    private static func hookState(installed: Bool, outdated: Bool) -> String {
        let state = Text.installedState(installed)
        return outdated ? "\(state) (\(Text.outdated))" : state
    }

    private static func eventLines(_ input: DiagnosticsInput) -> [String] {
        let events = input.recentEvents.sorted { $0.id > $1.id }
        var lines = [Text.eventsCount(events.count)]
        if events.isEmpty {
            lines.append(Text.none)
        }
        lines += events.map { event in
            let agent = Text.agentLabel(name: input.names.name(for: event.mascot), isTest: event.isTest)
            return "\(DiagnosticsFormat.time(event.date, timeZone: input.timeZone))  \(agent)  \(DiagnosticsFormat.eventDescription(event))"
        }
        return lines
    }
}
