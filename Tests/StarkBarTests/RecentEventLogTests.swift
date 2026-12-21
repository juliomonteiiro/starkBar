import XCTest
@testable import StarkBarCore

final class RecentEventLogTests: XCTestCase {
    private func record(_ log: inout RecentEventLog, _ count: Int, session: String = "session-abcdefgh") {
        for index in 0..<count {
            log.record(EventFactory.make(.toolStarted, at: EventFactory.epoch.addingTimeInterval(Double(index)), session: session))
        }
    }

    func testRingKeepsOnlyTheLastFiftyEvents() {
        var log = RecentEventLog()
        record(&log, 73)
        XCTAssertEqual(RecentEventLog.defaultCapacity, 50)
        XCTAssertEqual(log.entries.count, 50)
        XCTAssertEqual(log.entries.first?.id, 24)
        XCTAssertEqual(log.entries.last?.id, 73)
    }

    func testNewestFirstOrderingAndMonotonicIDs() {
        var log = RecentEventLog(capacity: 3)
        record(&log, 5)
        XCTAssertEqual(log.newestFirst.map(\.id), [5, 4, 3])
        XCTAssertEqual(log.newestFirst.map(\.date), (2...4).reversed().map { EventFactory.epoch.addingTimeInterval(Double($0)) })
    }

    func testCapacityIsAtLeastOne() {
        var log = RecentEventLog(capacity: 0)
        record(&log, 3)
        XCTAssertEqual(log.entries.count, 1)
    }

    func testKeepsSourceKindAndTestFlag() throws {
        var log = RecentEventLog()
        log.record(EventFactory.make(.permissionRequested, source: .cursor))
        let entry = try XCTUnwrap(log.entries.first)
        XCTAssertEqual(entry.source, .cursor)
        XCTAssertEqual(entry.kind, .permissionRequested)
        XCTAssertEqual(entry.mascot, AgentSource.cursor.mascot)
        XCTAssertTrue(entry.isTest)
    }

    func testSessionIsAbbreviatedAndTheFullIdentifierIsNeverStored() throws {
        var log = RecentEventLog()
        let full = "0123456789-ABCDEF-secret-session-id"
        log.record(EventFactory.make(.toolStarted, session: full))
        let entry = try XCTUnwrap(log.entries.first)
        XCTAssertEqual(entry.sessionShort, "0123…n-id")
        XCTAssertFalse(String(reflecting: log).contains(full))
    }

    func testShortSessionsStayAsTheyAre() throws {
        var log = RecentEventLog()
        log.record(EventFactory.make(.toolStarted, session: "s1"))
        XCTAssertEqual(log.entries.first?.sessionShort, "s1")
    }

    func testInvalidSessionIsReplacedByAPlaceholder() throws {
        var log = RecentEventLog()
        log.record(EventFactory.make(.toolStarted, session: "rm -rf /; echo \"$SECRET\""))
        XCTAssertEqual(log.entries.first?.sessionShort, Strings.Diagnostics.invalidSession)
        log.record(EventFactory.make(.toolStarted, session: String(repeating: "x", count: 200)))
        XCTAssertEqual(log.entries.last?.sessionShort, Strings.Diagnostics.invalidSession)
        log.record(EventFactory.make(.toolStarted, session: String(repeating: "x", count: 80)))
        XCTAssertEqual(log.entries.last?.sessionShort, "xxxx…xxxx")
    }

    func testToolNameIsKeptOnlyWhenItPassesIdentifierValidation() {
        var log = RecentEventLog()
        log.record(EventFactory.make(.toolStarted, tool: "Bash"))
        log.record(EventFactory.make(.toolStarted, tool: "mcp__server.tool:run-1"))
        log.record(EventFactory.make(.toolStarted, tool: "ls -la /Users/x"))
        log.record(EventFactory.make(.toolStarted, tool: String(repeating: "t", count: 81)))
        log.record(EventFactory.make(.toolStarted, tool: ""))
        log.record(EventFactory.make(.toolStarted))
        XCTAssertEqual(log.entries.map(\.toolName), ["Bash", "mcp__server.tool:run-1", nil, nil, nil, nil])
    }

    func testNotificationAndSubagentPayloadNeverReachTheLog() {
        var log = RecentEventLog()
        let secret = "SEGREDO-\(UUID().uuidString)"
        log.record(EventFactory.make(.notification, notification: secret, subagentID: secret))
        XCTAssertFalse(String(reflecting: log).contains(secret))
        XCTAssertEqual(
            Mirror(reflecting: log.entries[0]).children.compactMap(\.label),
            ["id", "date", "source", "kind", "sessionShort", "toolName", "isTest"],
            "um campo novo em RecentEvent precisa ser revisado quanto a dados sensíveis"
        )
    }

    func testValidatedIdentifierMatchesTheParserRules() {
        XCTAssertEqual(HookEventParser.validatedIdentifier("abc-1_2.3:4"), "abc-1_2.3:4")
        XCTAssertNil(HookEventParser.validatedIdentifier(""))
        XCTAssertNil(HookEventParser.validatedIdentifier("a b"))
        XCTAssertNil(HookEventParser.validatedIdentifier(String(repeating: "a", count: 81)))
        XCTAssertNotNil(HookEventParser.validatedIdentifier(String(repeating: "a", count: 80)))
    }
}

@MainActor
final class RecentEventCoordinatorTests: XCTestCase {
    func testCoordinatorRecordsEventsAndNotifiesNewestFirstWithoutPayload() throws {
        let fixture = try CoordinatorFixture.make(for: self)
        var received: [[RecentEvent]] = []
        fixture.coordinator.onRecentEventsChange = { received.append($0) }

        fixture.coordinator.apply(EventFactory.make(.sessionStart, session: "0123456789abcdef", tool: "Bash"))
        fixture.coordinator.apply(EventFactory.make(.toolStarted, session: "0123456789abcdef", source: .cursor, tool: "bad tool"))

        XCTAssertEqual(received.count, 2)
        XCTAssertEqual(received[1].map(\.kind), [.toolStarted, .sessionStart])
        XCTAssertEqual(received[1].first?.source, .cursor)
        XCTAssertNil(received[1].first?.toolName)
        XCTAssertEqual(received[1].last?.toolName, "Bash")
        XCTAssertEqual(fixture.coordinator.recentEvents.entries.count, 2)
    }

    func testLastEventDescriptionUsesTheAbbreviatedSession() throws {
        let fixture = try CoordinatorFixture.make(for: self)
        fixture.coordinator.apply(EventFactory.make(.toolStarted, session: "0123456789abcdef"))
        XCTAssertTrue(fixture.coordinator.lastEventDescription.contains("0123…cdef"))
        XCTAssertFalse(fixture.coordinator.lastEventDescription.contains("0123456789abcdef"))
    }

    func testRingNeverGrowsPastFiftyThroughTheCoordinator() throws {
        let fixture = try CoordinatorFixture.make(for: self)
        for index in 0..<80 {
            fixture.coordinator.apply(EventFactory.make(.thinkingTick, at: EventFactory.epoch.addingTimeInterval(Double(index))))
        }
        XCTAssertEqual(fixture.coordinator.recentEvents.entries.count, 50)
    }
}
