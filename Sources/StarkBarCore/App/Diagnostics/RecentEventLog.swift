import Foundation

struct RecentEvent: Equatable, Sendable, Identifiable {
    let id: Int
    let date: Date
    let source: AgentSource
    let kind: AssistantEventKind
    let sessionShort: String
    let toolName: String?
    let isTest: Bool

    var mascot: MascotKind {
        source.mascot
    }
}

struct RecentEventLog: Equatable, Sendable {
    static let defaultCapacity = 50

    private(set) var entries: [RecentEvent] = []
    let capacity: Int
    private var nextID = 1

    init(capacity: Int = RecentEventLog.defaultCapacity) {
        self.capacity = max(capacity, 1)
    }

    var newestFirst: [RecentEvent] {
        entries.reversed()
    }

    mutating func record(_ event: AssistantEvent) {
        let session = HookEventParser.validatedIdentifier(event.sessionID) ?? Strings.Diagnostics.invalidSession
        entries.append(RecentEvent(
            id: nextID,
            date: event.receivedAt,
            source: event.source,
            kind: event.kind,
            sessionShort: DiagnosticsFormat.abbreviatedSessionID(session),
            toolName: event.toolName.flatMap(HookEventParser.validatedIdentifier),
            isTest: event.isTestEvent
        ))
        nextID += 1
        if entries.count > capacity {
            entries.removeFirst(entries.count - capacity)
        }
    }
}
