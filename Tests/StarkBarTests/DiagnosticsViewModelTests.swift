import XCTest
@testable import StarkBarCore

final class DiagnosticsViewModelTests: XCTestCase {
    private typealias Headline = Strings.Diagnostics.Headline
    private typealias RowID = DiagnosticsViewModel.RowID

    private func assertBanner(
        _ status: DiagnosticsViewModel.Status, _ headline: String,
        _ change: (inout DiagnosticsFactory.Setup) -> Void,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let banner = DiagnosticsFactory.model(change).banner
        XCTAssertEqual(banner.status, status, file: file, line: line)
        XCTAssertEqual(banner.headline, headline, file: file, line: line)
    }

    func testHealthyMacIsAllGoodWithFiveCardsInOrder() {
        let model = DiagnosticsFactory.model()
        XCTAssertEqual(model.banner.status, .ok)
        XCTAssertEqual(model.banner.headline, Strings.Diagnostics.allGood)
        XCTAssertEqual(model.banner.problemCount, 0)
        XCTAssertEqual(model.cards.map(\.id), [.touchBar, .server, .hooks, .environment, .stats, .sessions])
        XCTAssertTrue(model.problemRows.isEmpty)
    }

    func testEachOverallStateHasItsOwnHeadlineAndSeverity() {
        assertBanner(.error, Headline.serverFailed) { $0.serverState = .failed("porta ocupada") }
        assertBanner(.error, Headline.hardwareMissing) { $0.hardware = false }
        assertBanner(.error, Headline.touchBarServerDown) { $0.touchBarServer = false }
        assertBanner(.error, Headline.globalUnavailable) { $0.selectorsPresent = false }
        assertBanner(.error, Headline.globalUnavailable) { $0.frameworkLoadable = false }
        assertBanner(.error, Headline.publicAPIMissing) { $0.publicAPI = false }
        assertBanner(.attention, Headline.serverStopped) { $0.serverState = .stopped }
        assertBanner(.attention, Headline.globalOffScreen) {
            $0.globalActive = false
            $0.lanes = [AgentLane(mascot: .jarvis, state: .working), AgentLane(mascot: .ultron, state: .inactive)]
        }
        assertBanner(.attention, Headline.hooksOutdated) { $0.claudeOutdated = true }
        assertBanner(.attention, Headline.hooksOutdated) { $0.cursorOutdated = true }
        assertBanner(.attention, Headline.hooksMissing) {
            $0.claudeInstalled = false
            $0.cursorInstalled = false
        }
        assertBanner(.attention, Headline.controlStripDown) { $0.controlStrip = false }
        assertBanner(.attention, Headline.presentationMode) { $0.presentationMode = .functionKeys }
        assertBanner(.attention, Headline.presentationMode) { $0.presentationMode = .other("x") }
        assertBanner(.attention, Headline.sipDisabled) { $0.sip = false }
    }

    func testStandingByWithoutVisibleAgentIsNotAProblem() {
        let model = DiagnosticsFactory.model { $0.globalActive = false }
        XCTAssertEqual(model.banner.status, .ok)
        XCTAssertEqual(model.row(RowID.globalPresentation)?.value, Strings.Diagnostics.Value.standingBy)
    }

    func testUnknownNeverWeighsOnTheOverallState() {
        let model = DiagnosticsFactory.model {
            $0.sip = nil
            $0.serverState = .starting
            $0.presentationMode = .notVerified
        }
        XCTAssertEqual(model.banner.status, .ok)
        XCTAssertEqual(model.row(RowID.sip)?.status, .unknown)
        XCTAssertEqual(model.row(RowID.serverState)?.status, .unknown)
        XCTAssertEqual(model.row(RowID.presentationMode)?.status, .unknown)
        XCTAssertEqual(model.row(RowID.sip)?.badgeText, Strings.Diagnostics.statusUnknown)
    }

    func testTheWorstStateWinsRegardlessOfListOrder() {
        let model = DiagnosticsFactory.model {
            $0.sip = false
            $0.claudeOutdated = true
            $0.publicAPI = false
            $0.serverState = .failed("x")
        }
        XCTAssertEqual(model.banner.headline, Headline.serverFailed)
        XCTAssertEqual(model.banner.status, .error)
        XCTAssertEqual(model.banner.problemCount, 4)
        XCTAssertTrue(model.banner.detail.contains(Strings.Diagnostics.moreIssues(3)))
        XCTAssertTrue(model.banner.detail.hasPrefix(Strings.Diagnostics.Cause.serverFailed))
    }

    func testAnErrorBeatsAnAttentionEvenWhenTheAttentionComesFirstInTheEnum() {
        let model = DiagnosticsFactory.model {
            $0.claudeOutdated = true
            $0.publicAPI = false
        }
        XCTAssertEqual(model.banner.headline, Headline.publicAPIMissing)
        let tie = DiagnosticsFactory.model {
            $0.sip = false
            $0.claudeOutdated = true
        }
        XCTAssertEqual(tie.banner.headline, Headline.hooksOutdated)
    }

    func testMissingHardwareMakesTheDependentRowsUnknownInsteadOfStackingErrors() {
        let model = DiagnosticsFactory.model {
            $0.hardware = false
            $0.touchBarServer = false
            $0.controlStrip = false
        }
        XCTAssertEqual(model.row(RowID.touchBarServer)?.status, .unknown)
        XCTAssertEqual(model.row(RowID.controlStrip)?.status, .unknown)
        XCTAssertEqual(model.banner.headline, Headline.hardwareMissing)
        XCTAssertEqual(model.banner.problemCount, 1)
    }

    func testProblemRowsCarryCauseAndActionAndHealthyRowsDoNot() {
        let broken = DiagnosticsFactory.model {
            $0.serverState = .failed("porta ocupada")
            $0.claudeOutdated = true
            $0.sip = false
        }
        XCTAssertFalse(broken.problemRows.isEmpty)
        for row in broken.problemRows {
            XCTAssertEqual(row.cause?.isEmpty, false, row.id)
            XCTAssertEqual(row.action?.isEmpty, false, row.id)
            XCTAssertNotNil(row.issue, row.id)
        }
        for row in DiagnosticsFactory.model().cards.flatMap(\.rows) {
            XCTAssertNil(row.cause, row.id)
            XCTAssertNil(row.action, row.id)
        }
    }

    func testFailedServerRowKeepsTheReasonAndShowsAFailedBadge() throws {
        let row = try XCTUnwrap(DiagnosticsFactory.model { $0.serverState = .failed("porta ocupada") }.row(RowID.serverState))
        XCTAssertEqual(row.status, .error)
        XCTAssertEqual(row.badgeText, Strings.Diagnostics.Value.failedBadge)
        XCTAssertTrue(row.value.contains("porta ocupada"))
    }

    func testHooksAreReportedPerAgentWithAnOutdatedBadge() throws {
        let model = DiagnosticsFactory.model { $0.cursorOutdated = true }
        let claude = try XCTUnwrap(model.row(RowID.claudeHooks))
        let cursor = try XCTUnwrap(model.row(RowID.cursorHooks))
        XCTAssertEqual(claude.status, .ok)
        XCTAssertEqual(claude.badgeText, Strings.Diagnostics.statusOK)
        XCTAssertEqual(cursor.status, .attention)
        XCTAssertEqual(cursor.badgeText, Strings.Diagnostics.Value.outdated)
        XCTAssertEqual(model.card(.hooks)?.status, .attention)
    }

    func testUsingASingleAgentIsNotWarnedAboutTheOther() throws {
        let model = DiagnosticsFactory.model { $0.cursorInstalled = false }
        XCTAssertEqual(model.banner.status, .ok)
        XCTAssertEqual(model.row(RowID.cursorHooks)?.status, .unknown)
        XCTAssertEqual(model.row(RowID.cursorHooks)?.value, Strings.Diagnostics.Value.notInstalled)
    }

    func testCardStatusIsTheWorstRowAndUnknownOnlyWinsWhenAlone() {
        let model = DiagnosticsFactory.model {
            $0.serverState = .stopped
            $0.sip = nil
        }
        XCTAssertEqual(model.card(.server)?.status, .attention)
        XCTAssertEqual(model.card(.environment)?.status, .unknown)
        XCTAssertEqual(model.card(.touchBar)?.status, .ok)
        XCTAssertNil(model.card(.sessions)?.status)
    }

    func testSessionsCardAbbreviatesIdentifiersAndCapsTheList() throws {
        let sessions = (0..<9).map { DiagnosticsFactory.session("0123456789-session-\($0)-abcdef") }
        let model = DiagnosticsFactory.model { $0.sessions = sessions }
        let card = try XCTUnwrap(model.card(.sessions))
        let items = card.rows.filter { $0.id.hasPrefix(RowID.sessionItemPrefix) }
        XCTAssertEqual(items.count, DiagnosticsViewModel.maximumListedSessions)
        XCTAssertTrue(items.allSatisfy { $0.label.contains("0123…cdef") })
        XCTAssertEqual(card.rows.first { $0.id == RowID.sessionOverflow }?.value, Strings.Diagnostics.Value.otherSessions(3))
        XCTAssertEqual(model.row(RowID.sessionCount)?.value, "9")
        XCTAssertFalse(card.rows.contains { $0.label.contains("session-0") })
    }

    func testHookFilePathsShowTheHomeAsTilde() {
        let model = DiagnosticsFactory.model()
        XCTAssertEqual(model.row(RowID.claudeFile)?.value, "~/.claude/settings.json")
        XCTAssertEqual(model.row(RowID.cursorFile)?.value, "~/.cursor/hooks.json")
    }

    func testRowsAreLabelledAndValuedFromTheSameInput() {
        let model = DiagnosticsFactory.model()
        XCTAssertEqual(model.row(RowID.serverPort)?.value, "127.0.0.1:53333")
        XCTAssertEqual(model.row(RowID.memory)?.value, "16 GB")
        XCTAssertEqual(model.row(RowID.macOS)?.value, "14.8 (23J1)")
        XCTAssertEqual(model.row(RowID.foregroundApp)?.value, "Cursor")
        XCTAssertNil(model.row(RowID.foregroundApp)?.status)
        XCTAssertEqual(model.row(RowID.serverState)?.badgeText, Strings.Diagnostics.statusOK)
    }

    func testRowIDsAreUniqueAndTheModelIsEquatable() {
        let model = DiagnosticsFactory.model { $0.sessions = [DiagnosticsFactory.session("abc")] }
        let ids = model.cards.flatMap(\.rows).map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertEqual(model, DiagnosticsFactory.model { $0.sessions = [DiagnosticsFactory.session("abc")] })
        XCTAssertNotEqual(model, DiagnosticsFactory.model())
    }

    func testCustomAgentNamesAppearInTheSessionLanes() {
        var preferences = StarkBarPreferences()
        preferences[agent: .jarvis].displayName = "Claude"
        let model = DiagnosticsFactory.model { $0.names = AgentNames(preferences: preferences) }
        XCTAssertEqual(model.row(RowID.sessionLanePrefix + MascotKind.jarvis.rawValue)?.label, "Claude")
    }
}
