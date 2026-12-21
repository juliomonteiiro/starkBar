import XCTest
@testable import StarkBarCore

final class DiagnosticsFormatTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC") ?? .current

    func testSessionAbbreviationOnlyAffectsLongIdentifiers() {
        XCTAssertEqual(DiagnosticsFormat.abbreviatedSessionID("12345678"), "12345678")
        XCTAssertEqual(DiagnosticsFormat.abbreviatedSessionID("123456789"), "1234…6789")
        XCTAssertEqual(DiagnosticsFormat.abbreviatedSessionID(""), "")
    }

    func testPersonalPathsBecomeTildeForTheHomeAndForAnyOtherUser() {
        let home = "/Users/alice"
        XCTAssertEqual(DiagnosticsFormat.displayPath("/Users/alice/.claude/settings.json", home: home), "~/.claude/settings.json")
        XCTAssertEqual(DiagnosticsFormat.redactingPersonalPaths(in: "x /Users/maria/a y", home: home), "x ~/a y")
        XCTAssertEqual(DiagnosticsFormat.redactingPersonalPaths(in: "(\"/Users/maria/a\")", home: home), "(\"~/a\")")
        XCTAssertEqual(DiagnosticsFormat.redactingPersonalPaths(in: "/Library/x", home: home), "/Library/x")
        XCTAssertEqual(DiagnosticsFormat.redactingPersonalPaths(in: "/Users/alice/a", home: "/Users/alice/"), "~/a")
    }

    func testRedactionToleratesAnEmptyOrRootHome() {
        XCTAssertEqual(DiagnosticsFormat.redactingPersonalPaths(in: "/a/b", home: ""), "/a/b")
        XCTAssertEqual(DiagnosticsFormat.redactingPersonalPaths(in: "/a/b", home: "/"), "/a/b")
    }

    func testTimeAndFileTimestampUseTheRequestedTimeZone() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(DiagnosticsFormat.time(date, timeZone: utc), "08:00:00")
        XCTAssertEqual(DiagnosticsFormat.fileTimestamp(date, timeZone: utc), "20270115-080000")
        let saoPaulo = TimeZone(identifier: "America/Sao_Paulo") ?? utc
        XCTAssertEqual(DiagnosticsFormat.time(date, timeZone: saoPaulo), "05:00:00")
        XCTAssertEqual(Strings.Diagnostics.reportFileName(timestamp: "20270115-080000"), "StarkBar-diagnostico-20270115-080000.txt")
    }

    func testEventDescriptionJoinsKindToolAndSession() {
        var log = RecentEventLog()
        log.record(EventFactory.make(.toolFailed, session: "0123456789", tool: "Bash"))
        XCTAssertEqual(
            DiagnosticsFormat.eventDescription(log.entries[0]),
            "Ferramenta falhou · Bash · sessão 0123…6789"
        )
    }

    func testEveryEventKindHasATitle() {
        let kinds: [AssistantEventKind] = [
            .sessionStart, .promptSubmitted, .toolStarted, .toolFinished, .toolFailed, .thinkingTick, .permissionRequested,
            .notification, .turnCompleted, .turnFailed, .turnAborted, .subagentStarted, .subagentStopped, .sessionEnded
        ]
        XCTAssertEqual(Set(kinds.map(Strings.Diagnostics.eventTitle)).count, kinds.count)
    }

    func testSIPAndServerDescriptions() {
        XCTAssertEqual(DiagnosticsFormat.sipDescription(nil), Strings.Diagnostics.notVerified)
        XCTAssertNotEqual(DiagnosticsFormat.sipDescription(true), DiagnosticsFormat.sipDescription(false))
        XCTAssertTrue(DiagnosticsFormat.serverStateDescription(.failed("porta")).contains("porta"))
        XCTAssertEqual(DiagnosticsFormat.capitalizingFirstLetter("ok agora"), "Ok agora")
    }
}
