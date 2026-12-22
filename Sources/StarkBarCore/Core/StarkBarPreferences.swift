import Foundation

struct StarkBarPreferences: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 6
    static let legacySchemaVersion = 1
    static let onboardingIntroducedInSchemaVersion = 3
    static let agentCatalogIntroducedInSchemaVersion = 4
    static let perAgentTapIntroducedInSchemaVersion = 5
    static let statsIntroducedInSchemaVersion = 6

    enum Defaults {
        static let completedFeedbackSeconds: TimeInterval = 4.2
        static let errorFeedbackSeconds: TimeInterval = 5
        static let inactivityTimeoutSeconds: TimeInterval = 30 * 60
        static let staleWorkTimeoutSeconds: TimeInterval = 10 * 60
        static let enabledMascots: Set<MascotKind> = Set(MascotKind.allCases)
        static let serverPort: UInt16 = 53_777
        static let forcesReducedMotion = false
        static let attentionAfterSeconds: TimeInterval = 15
        static let urgentAfterSeconds: TimeInterval = 45
        static let logLevel: LogLevel = .info
        static let hasCompletedOnboarding = false
    }

    enum Limits {
        static let feedbackSeconds: ClosedRange<TimeInterval> = 1...30
        static let inactivityTimeoutSeconds: ClosedRange<TimeInterval> = 300...14_400
        static let staleWorkTimeoutSeconds: ClosedRange<TimeInterval> = 60...7_200
        static let serverPort: ClosedRange<Int> = 1_024...65_535
        static let attentionAfterSeconds: ClosedRange<TimeInterval> = 5...300
        static let urgentAfterSeconds: ClosedRange<TimeInterval> = 10...900
        static let minimumUrgencyGapSeconds: TimeInterval = 5
    }

    var schemaVersion: Int
    var completedFeedbackSeconds: TimeInterval
    var errorFeedbackSeconds: TimeInterval
    var inactivityTimeoutSeconds: TimeInterval
    var staleWorkTimeoutSeconds: TimeInterval
    var enabledMascots: Set<MascotKind>
    var serverPort: UInt16
    var forcesReducedMotion: Bool
    var attentionAfterSeconds: TimeInterval
    var urgentAfterSeconds: TimeInterval
    var appearance: AppearancePreferences
    var agents: [MascotKind: AgentPreferences] {
        didSet {
            let complete = Self.completeAgents(agents)
            if complete != agents {
                agents = complete
            }
        }
    }

    var tap: TapPreferences
    var touchBar: TouchBarPreferences
    var bar: BarPreferences
    var presentation: PresentationPreferences
    var stats: StatsPreferences
    var logLevel: LogLevel
    var hasCompletedOnboarding: Bool

    static let standard = StarkBarPreferences()

    init(
        schemaVersion: Int = StarkBarPreferences.currentSchemaVersion,
        completedFeedbackSeconds: TimeInterval = Defaults.completedFeedbackSeconds,
        errorFeedbackSeconds: TimeInterval = Defaults.errorFeedbackSeconds,
        inactivityTimeoutSeconds: TimeInterval = Defaults.inactivityTimeoutSeconds,
        staleWorkTimeoutSeconds: TimeInterval = Defaults.staleWorkTimeoutSeconds,
        enabledMascots: Set<MascotKind> = Defaults.enabledMascots,
        serverPort: UInt16 = Defaults.serverPort,
        forcesReducedMotion: Bool = Defaults.forcesReducedMotion,
        attentionAfterSeconds: TimeInterval = Defaults.attentionAfterSeconds,
        urgentAfterSeconds: TimeInterval = Defaults.urgentAfterSeconds,
        appearance: AppearancePreferences = AppearancePreferences(),
        agents: [MascotKind: AgentPreferences] = [:],
        tap: TapPreferences = TapPreferences(),
        touchBar: TouchBarPreferences = TouchBarPreferences(),
        bar: BarPreferences = BarPreferences(),
        presentation: PresentationPreferences = PresentationPreferences(),
        stats: StatsPreferences = StatsPreferences(),
        logLevel: LogLevel = Defaults.logLevel,
        hasCompletedOnboarding: Bool = Defaults.hasCompletedOnboarding
    ) {
        self.schemaVersion = schemaVersion
        self.completedFeedbackSeconds = completedFeedbackSeconds
        self.errorFeedbackSeconds = errorFeedbackSeconds
        self.inactivityTimeoutSeconds = inactivityTimeoutSeconds
        self.staleWorkTimeoutSeconds = staleWorkTimeoutSeconds
        self.enabledMascots = enabledMascots
        self.serverPort = serverPort
        self.forcesReducedMotion = forcesReducedMotion
        self.attentionAfterSeconds = attentionAfterSeconds
        self.urgentAfterSeconds = urgentAfterSeconds
        self.appearance = appearance
        self.agents = Self.completeAgents(agents)
        self.tap = tap
        self.touchBar = touchBar
        self.bar = bar
        self.presentation = presentation
        self.stats = stats
        self.logLevel = logLevel
        self.hasCompletedOnboarding = hasCompletedOnboarding
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case completedFeedbackSeconds
        case errorFeedbackSeconds
        case inactivityTimeoutSeconds
        case staleWorkTimeoutSeconds
        case enabledMascots
        case serverPort
        case forcesReducedMotion
        case attentionAfterSeconds
        case urgentAfterSeconds
        case appearance
        case agents
        case tap
        case touchBar
        case bar
        case presentation
        case stats
        case logLevel
        case hasCompletedOnboarding
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let mascotNames = try container.decodeIfPresent([String].self, forKey: .enabledMascots)
        let storedAgents = try container.decodeIfPresent([String: AgentPreferences].self, forKey: .agents) ?? [:]
        let storedVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? Self.legacySchemaVersion
        var enabled = mascotNames.map { Set($0.compactMap(MascotKind.init(rawValue:))) } ?? Defaults.enabledMascots
        if storedVersion < Self.agentCatalogIntroducedInSchemaVersion {
            enabled.formUnion(MascotKind.introducedInSchemaVersion4)
        }
        let legacyTap = try container.decodeIfPresent(LegacyTapPreferences.self, forKey: .tap)
        self.init(
            schemaVersion: storedVersion,
            completedFeedbackSeconds: try container.decodeIfPresent(TimeInterval.self, forKey: .completedFeedbackSeconds) ?? Defaults.completedFeedbackSeconds,
            errorFeedbackSeconds: try container.decodeIfPresent(TimeInterval.self, forKey: .errorFeedbackSeconds) ?? Defaults.errorFeedbackSeconds,
            inactivityTimeoutSeconds: try container.decodeIfPresent(TimeInterval.self, forKey: .inactivityTimeoutSeconds) ?? Defaults.inactivityTimeoutSeconds,
            staleWorkTimeoutSeconds: try container.decodeIfPresent(TimeInterval.self, forKey: .staleWorkTimeoutSeconds) ?? Defaults.staleWorkTimeoutSeconds,
            enabledMascots: enabled,
            serverPort: try container.decodeIfPresent(UInt16.self, forKey: .serverPort) ?? Defaults.serverPort,
            forcesReducedMotion: try container.decodeIfPresent(Bool.self, forKey: .forcesReducedMotion) ?? Defaults.forcesReducedMotion,
            attentionAfterSeconds: try container.decodeIfPresent(TimeInterval.self, forKey: .attentionAfterSeconds) ?? Defaults.attentionAfterSeconds,
            urgentAfterSeconds: try container.decodeIfPresent(TimeInterval.self, forKey: .urgentAfterSeconds) ?? Defaults.urgentAfterSeconds,
            appearance: try container.decodeIfPresent(AppearancePreferences.self, forKey: .appearance) ?? AppearancePreferences(),
            agents: Dictionary(
                storedAgents.compactMap { name, value in MascotKind(rawValue: name).map { ($0, value) } },
                uniquingKeysWith: { first, _ in first }
            ),
            tap: try container.decodeIfPresent(TapPreferences.self, forKey: .tap) ?? TapPreferences(),
            touchBar: try container.decodeIfPresent(TouchBarPreferences.self, forKey: .touchBar) ?? TouchBarPreferences(),
            bar: try container.decodeIfPresent(BarPreferences.self, forKey: .bar) ?? BarPreferences(),
            presentation: try container.decodeIfPresent(PresentationPreferences.self, forKey: .presentation) ?? PresentationPreferences(),
            stats: storedVersion >= Self.statsIntroducedInSchemaVersion ? container.decodeTolerantly(StatsPreferences.self, forKey: .stats) ?? StatsPreferences() : StatsPreferences(),
            logLevel: (try? container.decodeIfPresent(String.self, forKey: .logLevel)).flatMap(LogLevel.init(rawValue:)) ?? Defaults.logLevel,
            hasCompletedOnboarding: try container.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? Defaults.hasCompletedOnboarding
        )
        if storedVersion < Self.perAgentTapIntroducedInSchemaVersion, let legacyTap {
            applyLegacyTap(legacyTap)
        }
    }

    private mutating func applyLegacyTap(_ legacy: LegacyTapPreferences) {
        let customizedApp = legacy.focusBundleIdentifier != LegacyTapPreferences.formerDefaultBundleIdentifier
        for mascot in MascotKind.allCases {
            var agent = self[agent: mascot]
            agent.tapAction = legacy.action
            if legacy.action == .focusApp || customizedApp {
                agent.focusBundleIdentifier = legacy.focusBundleIdentifier
            }
            self[agent: mascot] = agent
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(completedFeedbackSeconds, forKey: .completedFeedbackSeconds)
        try container.encode(errorFeedbackSeconds, forKey: .errorFeedbackSeconds)
        try container.encode(inactivityTimeoutSeconds, forKey: .inactivityTimeoutSeconds)
        try container.encode(staleWorkTimeoutSeconds, forKey: .staleWorkTimeoutSeconds)
        try container.encode(enabledMascots, forKey: .enabledMascots)
        try container.encode(serverPort, forKey: .serverPort)
        try container.encode(forcesReducedMotion, forKey: .forcesReducedMotion)
        try container.encode(attentionAfterSeconds, forKey: .attentionAfterSeconds)
        try container.encode(urgentAfterSeconds, forKey: .urgentAfterSeconds)
        try container.encode(appearance, forKey: .appearance)
        try container.encode(Dictionary(uniqueKeysWithValues: agents.map { ($0.key.rawValue, $0.value) }), forKey: .agents)
        try container.encode(tap, forKey: .tap)
        try container.encode(touchBar, forKey: .touchBar)
        try container.encode(bar, forKey: .bar)
        try container.encode(presentation, forKey: .presentation)
        try container.encode(stats, forKey: .stats)
        try container.encode(logLevel, forKey: .logLevel)
        try container.encode(hasCompletedOnboarding, forKey: .hasCompletedOnboarding)
    }

    private static func completeAgents(_ agents: [MascotKind: AgentPreferences]) -> [MascotKind: AgentPreferences] {
        var result = agents
        for mascot in MascotKind.allCases where result[mascot] == nil {
            result[mascot] = AgentPreferences()
        }
        return result
    }

    subscript(agent mascot: MascotKind) -> AgentPreferences {
        get { agents[mascot] ?? AgentPreferences() }
        set { agents[mascot] = newValue }
    }

    func displayName(for mascot: MascotKind) -> String {
        self[agent: mascot].displayName ?? mascot.displayName
    }

    var orderedMascots: [MascotKind] {
        appearance.agentOrder
    }

    var fixedPriorityOrder: [MascotKind] {
        appearance.agentOrder
    }

    func focusBundleIdentifier(for mascot: MascotKind) -> String? {
        self[agent: mascot].resolvedFocusBundleIdentifier(for: mascot)
    }

    func isPaused(_ mascot: MascotKind) -> Bool {
        self[agent: mascot].isPaused
    }

    func isMuted(_ mascot: MascotKind) -> Bool {
        self[agent: mascot].isMuted
    }

    static func isValid(port: Int) -> Bool {
        Limits.serverPort.contains(port)
    }

    static func validatedPort(from text: String) -> UInt16? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Int(trimmed), isValid(port: value) else {
            return nil
        }
        return UInt16(value)
    }

    func isEnabled(_ mascot: MascotKind) -> Bool {
        enabledMascots.contains(mascot)
    }

    mutating func setEnabled(_ mascot: MascotKind, _ enabled: Bool) {
        if enabled {
            enabledMascots.insert(mascot)
        } else {
            enabledMascots.remove(mascot)
        }
    }

    func presentedLanes(from lanes: [AgentLane]) -> [AgentLane] {
        lanes.map { lane in
            guard isEnabled(lane.mascot) else {
                return lane.inactiveCopy
            }
            let agent = self[agent: lane.mascot]
            var presented = lane
            if !agent.urgencyEscalation {
                presented.urgency = .calm
            }
            if !agent.subagentSatellites {
                presented.subagentCount = 0
            }
            presented.presentsWhenIdle = touchBar.showsIdleAgents && (lane.state == .idle || lane.state == .inactive)
            return presented
        }
    }

    func sanitized() -> StarkBarPreferences {
        var result = self
        result.schemaVersion = Self.currentSchemaVersion
        result.completedFeedbackSeconds = Self.clamp(completedFeedbackSeconds, to: Limits.feedbackSeconds)
        result.errorFeedbackSeconds = Self.clamp(errorFeedbackSeconds, to: Limits.feedbackSeconds)
        result.inactivityTimeoutSeconds = Self.clamp(inactivityTimeoutSeconds, to: Limits.inactivityTimeoutSeconds)
        result.staleWorkTimeoutSeconds = Self.clamp(staleWorkTimeoutSeconds, to: Limits.staleWorkTimeoutSeconds)
        if !Self.isValid(port: Int(serverPort)) {
            result.serverPort = Defaults.serverPort
        }
        result.attentionAfterSeconds = Self.clamp(attentionAfterSeconds, to: Limits.attentionAfterSeconds)
        let urgent = Self.clamp(urgentAfterSeconds, to: Limits.urgentAfterSeconds)
        result.urgentAfterSeconds = max(urgent, result.attentionAfterSeconds + Limits.minimumUrgencyGapSeconds)
        result.appearance = appearance.sanitized()
        result.agents = agents.mapValues { $0.sanitized() }
        result.tap = tap.sanitized()
        result.touchBar = touchBar.sanitized()
        result.bar = bar.sanitized()
        result.presentation = presentation.sanitized()
        result.stats = stats.sanitized()
        return result
    }

    mutating func reset(_ section: PreferencesSection, includingServerPort: Bool = false) {
        let standard = StarkBarPreferences()
        switch section {
        case .assistants:
            enabledMascots = standard.enabledMascots
            agents = agents.mapValues { $0.resettingAssistantSettings() }
        case .appearance:
            appearance = standard.appearance
        case .behavior:
            completedFeedbackSeconds = standard.completedFeedbackSeconds
            errorFeedbackSeconds = standard.errorFeedbackSeconds
            attentionAfterSeconds = standard.attentionAfterSeconds
            urgentAfterSeconds = standard.urgentAfterSeconds
            forcesReducedMotion = standard.forcesReducedMotion
            bar = standard.bar
            presentation = standard.presentation
        case .touch:
            tap = standard.tap
            touchBar = standard.touchBar
            for mascot in MascotKind.allCases {
                agents[mascot]?.resetTapSettings()
            }
        case .stats:
            stats = standard.stats
        case .advanced:
            inactivityTimeoutSeconds = standard.inactivityTimeoutSeconds
            staleWorkTimeoutSeconds = standard.staleWorkTimeoutSeconds
            logLevel = standard.logLevel
            if includingServerPort {
                serverPort = standard.serverPort
            }
        }
    }

    mutating func resetAll(includingServerPort: Bool = false) {
        let port = serverPort
        let completedOnboarding = hasCompletedOnboarding
        self = StarkBarPreferences()
        hasCompletedOnboarding = completedOnboarding
        if !includingServerPort {
            serverPort = port
        }
    }

    func keepingOnboarding(of other: StarkBarPreferences) -> StarkBarPreferences {
        var result = self
        result.hasCompletedOnboarding = other.hasCompletedOnboarding
        return result
    }

    static func urgentRange(forAttention attention: TimeInterval) -> ClosedRange<TimeInterval> {
        let lower = max(Limits.urgentAfterSeconds.lowerBound, attention + Limits.minimumUrgencyGapSeconds)
        return lower...max(lower, Limits.urgentAfterSeconds.upperBound)
    }

    mutating func setAttentionAfter(_ seconds: TimeInterval) {
        attentionAfterSeconds = Self.clamp(seconds, to: Limits.attentionAfterSeconds)
        urgentAfterSeconds = Self.clamp(urgentAfterSeconds, to: Self.urgentRange(forAttention: attentionAfterSeconds))
    }

    mutating func setUrgentAfter(_ seconds: TimeInterval) {
        urgentAfterSeconds = Self.clamp(seconds, to: Self.urgentRange(forAttention: attentionAfterSeconds))
    }

    var urgencyThresholds: WaitUrgencyThresholds {
        WaitUrgencyThresholds(attentionAfter: attentionAfterSeconds, urgentAfter: urgentAfterSeconds)
    }

    private static func clamp(_ value: TimeInterval, to range: ClosedRange<TimeInterval>) -> TimeInterval {
        PreferencesValidation.clamp(value, to: range)
    }
}
