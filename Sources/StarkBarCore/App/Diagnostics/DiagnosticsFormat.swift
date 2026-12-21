import Foundation

enum DiagnosticsFormat {
    private typealias Text = Strings.Diagnostics

    static let sessionIDMaximumLength = 8
    static let sessionIDEdgeLength = 4
    static let ellipsis = "…"

    static func formatMemory(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .memory)
    }

    static func sipDescription(_ enabled: Bool?) -> String {
        switch enabled {
        case true:
            return Text.sipEnabled
        case false:
            return Text.sipDisabled
        case nil:
            return Text.notVerified
        }
    }

    static func serverStateDescription(_ state: LocalHTTPServerState) -> String {
        switch state {
        case .running:
            return Text.active
        case .failed(let reason):
            return Text.failed(reason)
        case .starting:
            return Text.starting
        case .stopped:
            return Text.inactive
        }
    }

    static func capitalizingFirstLetter(_ text: String) -> String {
        text.prefix(1).uppercased() + text.dropFirst()
    }

    static func abbreviatedSessionID(_ id: String) -> String {
        guard id.count > sessionIDMaximumLength else {
            return id
        }
        return "\(id.prefix(sessionIDEdgeLength))\(ellipsis)\(id.suffix(sessionIDEdgeLength))"
    }

    static func activitySummary(lanes: [AgentLane], names: AgentNames = .standard) -> String {
        let active = lanes.filter { $0.state != .inactive }
        guard !active.isEmpty else {
            return Text.noActiveSession
        }
        return active.map { "\(names.name(for: $0.mascot)) · \(Strings.AgentStates.title($0.state))" }.joined(separator: "   ")
    }

    static func displayPath(_ path: String, home: String) -> String {
        redactingPersonalPaths(in: path, home: home)
    }

    static func redactingPersonalPaths(in text: String, home: String) -> String {
        var result = text
        let trimmedHome = home.count > 1 && home.hasSuffix("/") ? String(home.dropLast()) : home
        if trimmedHome.count > 1 {
            result = result.replacingOccurrences(of: trimmedHome, with: "~")
        }
        return result.replacingOccurrences(of: "/Users/[^/\\s\"')]+", with: "~", options: .regularExpression)
    }

    static func time(_ date: Date, timeZone: TimeZone = .current) -> String {
        formatted(date, pattern: "HH:mm:ss", timeZone: timeZone)
    }

    static func fileTimestamp(_ date: Date, timeZone: TimeZone = .current) -> String {
        formatted(date, pattern: "yyyyMMdd-HHmmss", timeZone: timeZone)
    }

    private static func formatted(_ date: Date, pattern: String, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    static func eventDescription(_ event: RecentEvent) -> String {
        var parts = [Text.eventTitle(event.kind)]
        if let tool = event.toolName {
            parts.append(tool)
        }
        parts.append(Text.sessionLabel(event.sessionShort))
        return parts.joined(separator: " · ")
    }
}
