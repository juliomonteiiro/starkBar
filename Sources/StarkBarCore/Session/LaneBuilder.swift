import Foundation

enum LaneBuilder {
    static func lanes(
        from sessions: [AgentSession],
        thresholds: WaitUrgencyThresholds,
        now: Date
    ) -> [AgentLane] {
        MascotKind.allCases.map { mascot in
            let members = sessions.filter { $0.isActive && $0.source.mascot == mascot }
            let state = members.first?.state ?? .inactive
            return AgentLane(
                mascot: mascot,
                state: state,
                subagentCount: members.reduce(0) { $0 + $1.subagents.count },
                sessionCount: members.count,
                urgency: state == .waiting ? urgency(of: members, thresholds: thresholds, now: now) : .calm,
                lastActivityAt: members.map(\.lastActivityAt).max()
            )
        }
    }

    static func secondsUntilNextUrgencyChange(
        in sessions: [AgentSession],
        thresholds: WaitUrgencyThresholds,
        now: Date
    ) -> TimeInterval? {
        sessions
            .filter { $0.isActive && $0.state == .waiting }
            .compactMap { session -> TimeInterval? in
                guard let since = session.waitingSince else { return nil }
                return thresholds.secondsUntilNextLevel(afterWaiting: max(0, now.timeIntervalSince(since)))
            }
            .min()
    }

    private static func urgency(of members: [AgentSession], thresholds: WaitUrgencyThresholds, now: Date) -> WaitUrgency {
        let waits = members
            .filter { $0.state == .waiting }
            .compactMap(\.waitingSince)
            .map { max(0, now.timeIntervalSince($0)) }
        guard let longest = waits.max() else {
            return .calm
        }
        return thresholds.level(forWaited: longest)
    }
}
