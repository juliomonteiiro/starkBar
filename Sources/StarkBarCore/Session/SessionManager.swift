import Foundation

struct SessionSnapshot: Equatable, Sendable {
    var sessions: [AgentSession]
    var lanes: [AgentLane]

    var visibleSession: AgentSession? {
        sessions.first(where: \.isActive)
    }

    var visibleState: AssistantState {
        visibleSession?.state ?? .inactive
    }

    var visibleLanes: [AgentLane] {
        lanes.filter(\.isVisible)
    }
}

final class SessionManager: @unchecked Sendable {
    private var sessions: [String: AgentSession] = [:]
    private var recentFingerprints: [String: Date] = [:]
    private let duplicateWindow: TimeInterval
    private var inactivityTimeout: TimeInterval
    private var staleWorkTimeout: TimeInterval
    private var urgencyThresholds: WaitUrgencyThresholds
    private var hasUnreportedExpiration = false
    private let lock = NSLock()

    init(
        duplicateWindow: TimeInterval = SessionTimeouts.duplicateWindow,
        inactivityTimeout: TimeInterval = StarkBarPreferences.Defaults.inactivityTimeoutSeconds,
        staleWorkTimeout: TimeInterval = StarkBarPreferences.Defaults.staleWorkTimeoutSeconds,
        urgencyThresholds: WaitUrgencyThresholds = .standard
    ) {
        self.duplicateWindow = duplicateWindow
        self.inactivityTimeout = inactivityTimeout
        self.staleWorkTimeout = staleWorkTimeout
        self.urgencyThresholds = urgencyThresholds
    }

    convenience init(duplicateWindow: TimeInterval = SessionTimeouts.duplicateWindow, preferences: StarkBarPreferences) {
        self.init(
            duplicateWindow: duplicateWindow,
            inactivityTimeout: preferences.inactivityTimeoutSeconds,
            staleWorkTimeout: preferences.staleWorkTimeoutSeconds,
            urgencyThresholds: preferences.urgencyThresholds
        )
    }

    func update(preferences: StarkBarPreferences) {
        lock.withLock {
            inactivityTimeout = preferences.inactivityTimeoutSeconds
            staleWorkTimeout = preferences.staleWorkTimeoutSeconds
            urgencyThresholds = preferences.urgencyThresholds
        }
    }

    @discardableResult
    func apply(_ event: AssistantEvent, now: Date = Date()) -> SessionSnapshot {
        lock.withLock {
            expireSessions(now: now)
            integrate(event, now: now)
            pruneSessions(now: now)
            hasUnreportedExpiration = false
            return makeSnapshot(now: now)
        }
    }

    @discardableResult
    func markFeedbackAsIdle(sessionKey: String, now: Date = Date()) -> SessionSnapshot {
        lock.withLock {
            guard var session = sessions[sessionKey], session.state == .completed || session.state == .error else {
                return makeSnapshot(now: now)
            }
            session.state = .idle
            session.lastActivityAt = now
            session.clearTransientSignals()
            sessions[sessionKey] = session
            return makeSnapshot(now: now)
        }
    }

    func snapshot(now: Date = Date()) -> SessionSnapshot {
        lock.withLock {
            expireSessions(now: now)
            pruneSessions(now: now)
            return makeSnapshot(now: now)
        }
    }

    func reconcileExpirations(now: Date = Date()) -> SessionSnapshot? {
        lock.withLock {
            expireSessions(now: now)
            pruneSessions(now: now)
            guard hasUnreportedExpiration else {
                return nil
            }
            hasUnreportedExpiration = false
            return makeSnapshot(now: now)
        }
    }

    func secondsUntilNextUrgencyChange(now: Date = Date()) -> TimeInterval? {
        lock.withLock {
            LaneBuilder.secondsUntilNextUrgencyChange(
                in: Array(sessions.values),
                thresholds: urgencyThresholds,
                now: now
            )
        }
    }

    private func integrate(_ event: AssistantEvent, now: Date) {
        guard registerFingerprint(of: event, now: now) else {
            return
        }
        if event.kind == .subagentStopped {
            routeSubagentStop(event)
            return
        }
        let key = AgentSession.key(source: event.source, sessionID: event.sessionID)
        let existing = sessions[key]
        guard StateMachine.accepts(event.kind, in: existing?.state) else {
            return
        }
        var session = existing ?? AgentSession(
            source: event.source,
            sessionID: event.sessionID,
            state: .inactive,
            lastActivityAt: event.receivedAt
        )
        if session.state == .inactive {
            session.state = .idle
        }
        let previous = session.state
        session.state = StateMachine.nextState(from: session.state, event: event)
        session.track(event, from: previous)
        if let directory = event.workingDirectory {
            session.workingDirectory = directory
        }
        session.lastActivityAt = event.receivedAt
        sessions[key] = session
    }

    private func makeSnapshot(now: Date) -> SessionSnapshot {
        let ordered = sessions.values.sorted(by: Self.precedes)
        let lanes = LaneBuilder.lanes(from: ordered, thresholds: urgencyThresholds, now: now)
        return SessionSnapshot(sessions: ordered, lanes: lanes)
    }

    private func registerFingerprint(of event: AssistantEvent, now: Date) -> Bool {
        if event.kind.isSubagentEvent && event.subagentID == nil {
            return true
        }
        let fingerprint = [
            event.source.rawValue,
            event.sessionID,
            event.kind.rawValue,
            event.toolName ?? "",
            event.notificationType ?? "",
            event.subagentID ?? ""
        ].joined(separator: "|")
        recentFingerprints = recentFingerprints.filter { now.timeIntervalSince($0.value) < duplicateWindow }
        guard recentFingerprints[fingerprint] == nil else {
            return false
        }
        recentFingerprints[fingerprint] = now
        return true
    }

    private func routeSubagentStop(_ event: AssistantEvent) {
        guard let key = stopTargetKey(for: event), var session = sessions[key] else {
            return
        }
        session.subagents.stop(id: event.subagentID)
        session.lastActivityAt = max(session.lastActivityAt, event.receivedAt)
        sessions[key] = session
    }

    private func stopTargetKey(for event: AssistantEvent) -> String? {
        let own = AgentSession.key(source: event.source, sessionID: event.sessionID)
        guard let id = event.subagentID else {
            guard let session = sessions[own], session.isActive, session.subagents.count > 0 else {
                return nil
            }
            return own
        }
        if let session = sessions[own], session.isActive, session.subagents.contains(id) {
            return own
        }
        return sessions
            .filter { $0.value.isActive && $0.value.subagents.contains(id) }
            .keys
            .min()
    }

    private static func precedes(_ lhs: AgentSession, _ rhs: AgentSession) -> Bool {
        if lhs.state.priority != rhs.state.priority {
            return lhs.state.priority > rhs.state.priority
        }
        if lhs.lastActivityAt != rhs.lastActivityAt {
            return lhs.lastActivityAt > rhs.lastActivityAt
        }
        return lhs.key < rhs.key
    }

    private func expireSessions(now: Date) {
        for (key, session) in sessions where session.isActive {
            guard let target = expiredState(of: session, now: now) else {
                continue
            }
            var expired = session
            expired.state = target
            expired.clearTransientSignals()
            expired.trackInactivity(at: now)
            sessions[key] = expired
            hasUnreportedExpiration = true
        }
    }

    private func expiredState(of session: AgentSession, now: Date) -> AssistantState? {
        let silence = now.timeIntervalSince(session.lastActivityAt)
        let longRunning = session.toolInFlight
        let inactivityLimit = longRunning ? max(inactivityTimeout, SessionTimeouts.toolInFlightWindow) : inactivityTimeout
        if silence > inactivityLimit {
            return .inactive
        }
        switch session.state {
        case .waiting where silence > SessionTimeouts.orphanWaiting:
            return .idle
        case .thinking, .working:
            let workLimit = longRunning ? max(staleWorkTimeout, SessionTimeouts.toolInFlightWindow) : staleWorkTimeout
            return silence > workLimit ? .idle : nil
        default:
            return nil
        }
    }

    private func pruneSessions(now: Date) {
        for (key, session) in sessions where session.state == .inactive {
            if let since = session.inactiveSince, now.timeIntervalSince(since) > SessionTimeouts.inactiveRetention {
                sessions[key] = nil
            }
        }
        let overflow = sessions.count - SessionTimeouts.maximumSessions
        guard overflow > 0 else {
            return
        }
        let evictable = sessions.values.sorted { lhs, rhs in
            if lhs.state.priority != rhs.state.priority {
                return lhs.state.priority < rhs.state.priority
            }
            if lhs.lastActivityAt != rhs.lastActivityAt {
                return lhs.lastActivityAt < rhs.lastActivityAt
            }
            return lhs.key < rhs.key
        }
        evictable.prefix(overflow).forEach { sessions[$0.key] = nil }
    }
}
