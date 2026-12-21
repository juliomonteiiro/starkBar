import Foundation

enum TouchBarReadiness: Equatable, Sendable {
    case checking
    case ready
    case integrationUnavailable
    case noHardware
}

@MainActor
protocol OnboardingEnvironment: AnyObject {
    var globalIntegrationAvailable: Bool { get }
    var serverState: LocalHTTPServerState { get }
    var serverPort: UInt16 { get }
    var hookActions: HookActionsPresenter { get }
    var preferences: StarkBarPreferences { get }
    func updatePreferences(_ mutate: (inout StarkBarPreferences) -> Void)
    func touchBarHardwarePresent() async -> Bool
    func runDemo()
    func completeOnboarding()
}

@MainActor
final class OnboardingViewModel {
    static let stepCount = 3

    struct StepState: Equatable {
        var level: StatusLevel
        var badge: String
        var detail: String
    }

    struct HookRow: Equatable {
        var target: AgentSource
        var name: String
        var level: StatusLevel
        var badge: String
        var detail: String
        var installTitle: String
        var isAvailable = true
        var modeName = ""
        var showsTrustNotice = false
    }

    struct AgentRow: Equatable {
        var source: AgentSource
        var mascot: MascotKind
        var name: String
        var isEnabled: Bool
        var mode: IntegrationMode
        var modes: [IntegrationMode]
        var modeDetail: String
        var isAvailable: Bool
    }

    private let environment: OnboardingEnvironment
    private let loginItem: LoginItemControlling

    private(set) var touchBar: TouchBarReadiness = .checking
    private(set) var hookStatuses: [AgentSource: HookTargetStatus] = [:]
    private(set) var hasRunDemo = false
    private(set) var hookOutcome: HookActionsPresenter.Outcome?
    private(set) var hookFeedback: (text: String, isError: Bool)?
    private(set) var agentFeedback: (text: String, isError: Bool)?
    private(set) var loginFailure: String?
    var onChange: (() -> Void)?

    init(environment: OnboardingEnvironment, loginItem: LoginItemControlling) {
        self.environment = environment
        self.loginItem = loginItem
        readHooks()
    }

    var hookRows: [HookRow] {
        AgentCatalog.hookSources.compactMap { target in
            hookStatuses[target].map { Self.row(for: $0, summary: summary(for: target)) }
        }
    }

    var hooksHealth: HooksHealth {
        HooksHealth(summaries: AgentCatalog.hookSources.compactMap { source in
            environment.preferences.isEnabled(source.mascot) ? summary(for: source) : nil
        })
    }

    var agentRows: [AgentRow] {
        let preferences = environment.preferences
        return AgentCatalog.hookSources.map { source in
            let supported = AgentCatalog.adapter(for: source).supportedModes
            let mode = preferences[agent: source.mascot].integrationMode
            return AgentRow(
                source: source,
                mascot: source.mascot,
                name: Strings.Hooks.name(for: source),
                isEnabled: preferences.isEnabled(source.mascot),
                mode: mode,
                modes: IntegrationMode.allCases.filter { supported.contains($0) || $0 == mode || $0 == .ideExtension },
                modeDetail: Strings.IntegrationModes.detail(for: mode),
                isAvailable: AgentCatalog.adapter(for: source).isImplemented
            )
        }
    }

    var surfaceOptions: [PresentationSurface] {
        PresentationSurface.allCases
    }

    var selectedSurface: PresentationSurface {
        environment.preferences.presentation.surface
    }

    var surfaceDetail: String {
        let selected = selectedSurface
        switch (selected, touchBar) {
        case (.automatico, .noHardware):
            return Strings.Onboarding.surfaceAutomaticWithoutTouchBar
        case (.automatico, .integrationUnavailable):
            return Strings.Onboarding.surfaceAutomaticLimited
        case (.automatico, _):
            return Strings.Onboarding.surfaceAutomaticWithTouchBar
        case (.touchBar, .noHardware):
            return Strings.Onboarding.surfaceTouchBarMissing
        case (.touchBar, _):
            return Strings.Onboarding.surfaceTouchBar
        case (.hudFlutuante, _):
            return Strings.Onboarding.surfaceHUD
        case (.barraDeMenus, _):
            return Strings.Onboarding.surfaceMenuBar
        }
    }

    var agentsNote: String? {
        agentRows.contains(where: \.isEnabled) ? nil : Strings.Onboarding.agentsNone
    }

    var touchBarStep: StepState {
        switch touchBar {
        case .checking:
            return StepState(level: .neutral, badge: Strings.Onboarding.touchBarChecking, detail: Strings.Onboarding.touchBarCheckingDetail)
        case .ready:
            return StepState(level: .ok, badge: Strings.Onboarding.touchBarReadyBadge, detail: Strings.Onboarding.touchBarReadyDetail)
        case .integrationUnavailable:
            return StepState(level: .attention, badge: Strings.Onboarding.touchBarIntegrationBadge, detail: Strings.Onboarding.touchBarIntegrationDetail)
        case .noHardware:
            return StepState(level: .attention, badge: Strings.Onboarding.touchBarMissingBadge, detail: Strings.Onboarding.touchBarMissingDetail)
        }
    }

    var hooksStep: StepState {
        switch hooksHealth {
        case .ready:
            return StepState(level: .ok, badge: Strings.Onboarding.installedBadge, detail: "")
        case .outdated:
            return StepState(level: .attention, badge: Strings.Onboarding.outdatedBadge, detail: "")
        case .notInstalled:
            return StepState(level: .neutral, badge: Strings.Onboarding.notInstalledBadge, detail: "")
        }
    }

    var demoStep: StepState {
        let detail = touchBar == .noHardware ? Strings.Onboarding.demoDetailWithoutTouchBar : Strings.Onboarding.demoDetail
        return hasRunDemo
            ? StepState(level: .ok, badge: Strings.Onboarding.demoDoneBadge, detail: detail)
            : StepState(level: .neutral, badge: Strings.Onboarding.demoPendingBadge, detail: detail)
    }

    var demoButtonTitle: String {
        hasRunDemo ? Strings.Onboarding.demoAgainButton : Strings.Onboarding.demoButton
    }

    var serverIssue: String? {
        guard case let .failed(reason) = environment.serverState else {
            return nil
        }
        return Strings.Onboarding.serverIssue(port: environment.serverPort, reason: reason)
    }

    var completedSteps: Int {
        [touchBarStep.level, hooksStep.level, demoStep.level].filter { $0 == .ok }.count
    }

    var progressText: String {
        Strings.Onboarding.progress(done: completedSteps, total: Self.stepCount)
    }

    var loginStatus: LoginItemStatus {
        loginItem.status
    }

    var loginDetail: String {
        if let loginFailure {
            return Strings.Onboarding.loginFailure(loginFailure)
        }
        switch loginItem.status {
        case .requiresApproval:
            return Strings.Onboarding.loginApproval
        case .unavailable:
            return Strings.Onboarding.loginUnavailable
        case .enabled, .disabled:
            return Strings.Onboarding.loginOptional
        }
    }

    var loginIsOn: Bool {
        loginItem.status == .enabled || loginItem.status == .requiresApproval
    }

    func refresh() async {
        readHooks()
        loginFailure = nil
        guard touchBar == .checking else {
            onChange?()
            return
        }
        onChange?()
        let present = await environment.touchBarHardwarePresent()
        if !present {
            touchBar = .noHardware
        } else {
            touchBar = environment.globalIntegrationAvailable ? .ready : .integrationUnavailable
        }
        onChange?()
    }

    func refreshHooks() {
        readHooks()
        onChange?()
    }

    func refreshLive() {
        onChange?()
    }

    func installHooks(for target: AgentSource) {
        guard let outcome = environment.hookActions.install(targets: [target]) else {
            return
        }
        hookOutcome = outcome
        let trust = summary(for: target).trustNotice
        hookFeedback = outcome.isError
            ? (outcome.summary, true)
            : ([Strings.Onboarding.hooksInstalled(agent: Strings.Hooks.name(for: target)), trust].compactMap { $0 }.joined(separator: "\n"), false)
        readHooks()
        onChange?()
    }

    func setSurface(_ surface: PresentationSurface) {
        guard surface != selectedSurface else {
            return
        }
        environment.updatePreferences { $0.presentation.surface = surface }
        onChange?()
    }

    func setAgent(_ source: AgentSource, enabled: Bool) {
        environment.updatePreferences { $0.setEnabled(source.mascot, enabled) }
        readHooks()
        onChange?()
    }

    func setMode(_ mode: IntegrationMode, for source: AgentSource) {
        guard mode != environment.preferences[agent: source.mascot].integrationMode,
              let change = environment.hookActions.changeMode(to: mode, for: source) else {
            onChange?()
            return
        }
        agentFeedback = (change.outcome.summary, change.outcome.isError || !change.applied)
        if change.applied {
            environment.updatePreferences { $0[agent: source.mascot].integrationMode = mode }
        }
        readHooks()
        onChange?()
    }

    func runDemo() {
        environment.runDemo()
        hasRunDemo = true
        onChange?()
    }

    func setLoginEnabled(_ enabled: Bool) {
        loginFailure = nil
        do {
            try loginItem.setEnabled(enabled)
        } catch {
            loginFailure = error.localizedDescription
        }
        onChange?()
    }

    func openLoginSettings() {
        loginItem.openSystemSettings()
    }

    func finish() {
        environment.completeOnboarding()
    }

    private func readHooks() {
        let manager = environment.hookActions.manager
        hookStatuses = Dictionary(uniqueKeysWithValues: AgentCatalog.hookSources.map { ($0, manager.status(for: $0)) })
    }

    private func summary(for source: AgentSource) -> IntegrationSummary {
        environment.hookActions.manager.integrationSummary(
            for: source,
            mode: environment.preferences[agent: source.mascot].integrationMode
        )
    }

    private static func row(for status: HookTargetStatus, summary: IntegrationSummary) -> HookRow {
        guard status.isAvailable else {
            return HookRow(
                target: status.target,
                name: Strings.Hooks.name(for: status.target),
                level: .neutral,
                badge: Strings.Agents.unavailable,
                detail: Strings.Agents.unavailableDetail,
                installTitle: Strings.Onboarding.install,
                isAvailable: false
            )
        }
        let isManual = summary.mode == .manual || summary.mode == .ideExtension
        return HookRow(
            target: status.target,
            name: Strings.Hooks.name(for: status.target),
            level: summary.level,
            badge: summary.badge,
            detail: isManual ? summary.detail : Strings.Onboarding.hookDetail(summary: summary),
            installTitle: summary.installActionNeedsReinstall ? Strings.Onboarding.reinstall : Strings.Onboarding.install,
            isAvailable: summary.canInstall,
            modeName: summary.modeName,
            showsTrustNotice: summary.showsTrustNotice
        )
    }
}
