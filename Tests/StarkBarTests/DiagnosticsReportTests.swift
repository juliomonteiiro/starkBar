import XCTest
@testable import StarkBarCore

final class DiagnosticsReportTests: XCTestCase {
    private func report(_ change: (inout DiagnosticsFactory.Setup) -> Void = { _ in }) -> String {
        DiagnosticsReportBuilder.build(DiagnosticsFactory.input(change), memoryFormatter: { "\($0 / 1_073_741_824) GB" })
    }

    func testHealthyReportStartsWithTheOverviewAndHasNoProblemSection() {
        let text = report()
        XCTAssertTrue(text.contains(Strings.Diagnostics.overviewTitle))
        XCTAssertTrue(text.contains(Strings.Diagnostics.allGood))
        XCTAssertFalse(text.contains(Strings.Diagnostics.problemsSection))
    }

    func testProblemsListCauseAndSuggestedAction() {
        let text = report {
            $0.serverState = .failed("porta ocupada")
            $0.claudeOutdated = true
        }
        XCTAssertTrue(text.contains(Strings.Diagnostics.problemsSection))
        XCTAssertTrue(text.contains(Strings.Diagnostics.Headline.serverFailed))
        XCTAssertTrue(text.contains("\(Strings.Diagnostics.probableCause): \(Strings.Diagnostics.Cause.serverFailed)"))
        XCTAssertTrue(text.contains("\(Strings.Diagnostics.suggestedAction): \(Strings.Diagnostics.Action.hooksReinstall)"))
        XCTAssertTrue(text.contains("(\(Strings.Diagnostics.outdated))"))
    }

    func testReportNeverContainsAbsoluteUserPaths() {
        let text = report {
            $0.serverState = .failed("não abriu /Users/outra-pessoa/projeto/socket")
            $0.sessions = [DiagnosticsFactory.session("0123456789-secret-session")]
        }
        XCTAssertFalse(text.contains("/Users/"), text)
        XCTAssertFalse(text.contains(DiagnosticsFactory.home))
        XCTAssertTrue(text.contains("~/projeto/socket"))
    }

    func testReportNeverContainsFullSessionIdentifiers() {
        let full = "0123456789-secret-session"
        let text = report {
            $0.sessions = [DiagnosticsFactory.session(full), DiagnosticsFactory.session("ffeeddccbbaa-other", source: .cursor)]
            $0.events = DiagnosticsFactory.events(3)
        }
        XCTAssertFalse(text.contains(full))
        XCTAssertFalse(text.contains("ffeeddccbbaa-other"))
        XCTAssertFalse(text.contains("session-0-abcdefgh"))
        XCTAssertTrue(text.contains("0123…sion"))
    }

    func testRecentEventsAreListedNewestFirstWithTimeAgentAndEvent() throws {
        let text = report { $0.events = DiagnosticsFactory.events(2) }
        let lines = text.components(separatedBy: "\n")
        let header = try XCTUnwrap(lines.firstIndex { $0.hasPrefix(Strings.Diagnostics.eventsSection) })
        XCTAssertEqual(lines[header], Strings.Diagnostics.eventsCount(2))
        XCTAssertTrue(lines[header + 1].hasPrefix("08:00:01"), lines[header + 1])
        XCTAssertTrue(lines[header + 1].contains("Ferramenta concluída · Bash"))
        XCTAssertTrue(lines[header + 2].hasPrefix("08:00:00"))
        XCTAssertTrue(lines[header + 2].contains("(teste)"))
    }

    func testReportEndsWithThePrivacyFooter() {
        XCTAssertTrue(report().hasSuffix(Strings.Diagnostics.reportFooter))
    }

    func testReportUsesTheSameOverallHeadlineAsTheWindow() {
        let input = DiagnosticsFactory.input { $0.sip = false }
        let model = DiagnosticsViewModel(input: input)
        XCTAssertTrue(DiagnosticsReportBuilder.build(input).contains(model.banner.headline))
    }
}
