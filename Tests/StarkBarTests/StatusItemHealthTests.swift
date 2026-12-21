import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class StatusItemHealthTests: XCTestCase {
    private func makeController(calls: CallLog = CallLog()) -> StatusItemController {
        StatusItemController(actions: .init(
            showPreferences: { calls.add("prefs") },
            showOnTouchBar: {}, showDiagnostics: {}, runDemo: {}, quit: {},
            showOnboarding: { calls.add("guide") },
            installHooks: { calls.add("install") },
            changePort: { calls.add("port") },
            refreshHealth: { calls.add("refresh") }
        ))
    }

    private func visibleTitles(_ menu: NSMenu) -> [String] {
        menu.items.filter { !$0.isHidden }.map(\.title)
    }

    func testHealthyStateAddsNothingAndKeepsTheBaseToolTip() {
        let controller = makeController()
        let menu = controller.makeMenu()
        controller.update(health: .healthy)
        XCTAssertFalse(visibleTitles(menu).contains(Strings.Menu.installHooks))
        XCTAssertEqual(controller.badge, .none)
        XCTAssertEqual(controller.toolTip, Strings.Menu.statusItemToolTip)
    }

    func testMissingHooksShowAMessageAndAnInstallItemAndAWarningBadge() throws {
        let calls = CallLog()
        let controller = makeController(calls: calls)
        let menu = controller.makeMenu()
        controller.update(health: StatusItemHealth(hooks: .notInstalled, server: .running, port: 53_777))

        let titles = visibleTitles(menu)
        XCTAssertEqual(Array(titles.prefix(3)), [Strings.Menu.hooksMissing, Strings.Menu.installHooks, ""])
        XCTAssertTrue(try XCTUnwrap(menu.items.first { $0.title == Strings.Menu.hooksMissing }).isEnabled == false)
        XCTAssertEqual(controller.badge, .warning)
        XCTAssertEqual(controller.toolTip, Strings.Menu.toolTip(status: Strings.Menu.hooksMissingToolTip))

        let install = try XCTUnwrap(menu.items.first { $0.title == Strings.Menu.installHooks })
        _ = (install.target as AnyObject).perform(try XCTUnwrap(install.action))
        XCTAssertEqual(calls.entries, ["install"])
    }

    func testOutdatedHooksOfferReinstall() {
        let controller = makeController()
        let menu = controller.makeMenu()
        controller.update(health: StatusItemHealth(hooks: .outdated, server: .running, port: 53_777))
        XCTAssertTrue(visibleTitles(menu).contains(Strings.Menu.hooksOutdated))
        XCTAssertTrue(visibleTitles(menu).contains(Strings.Menu.reinstallHooks))
        XCTAssertFalse(visibleTitles(menu).contains(Strings.Menu.installHooks))
        XCTAssertEqual(controller.badge, .warning)
    }

    func testServerFailureShowsTheCauseAndChangePortAndWinsOverHooks() throws {
        let calls = CallLog()
        let controller = makeController(calls: calls)
        let menu = controller.makeMenu()
        controller.update(health: StatusItemHealth(
            hooks: .notInstalled, server: .failed("Address already in use"), port: 54_000
        ))
        let message = try XCTUnwrap(visibleTitles(menu).first)
        XCTAssertTrue(message.contains("54000"))
        XCTAssertTrue(message.contains("já está em uso"))
        XCTAssertTrue(visibleTitles(menu).contains(Strings.Menu.changePort))
        XCTAssertEqual(controller.badge, .error)
        XCTAssertTrue(controller.toolTip.contains(Strings.Menu.serverFailedToolTip(port: 54_000)))

        let change = try XCTUnwrap(menu.items.first { $0.title == Strings.Menu.changePort })
        _ = (change.target as AnyObject).perform(try XCTUnwrap(change.action))
        XCTAssertEqual(calls.entries, ["port"])
    }

    func testRecoveringHidesTheWarningsAgain() {
        let controller = makeController()
        let menu = controller.makeMenu()
        controller.update(health: StatusItemHealth(hooks: .notInstalled, server: .failed("x"), port: 53_777))
        controller.update(health: .healthy)
        XCTAssertEqual(visibleTitles(menu).first, Strings.Menu.preferences)
        XCTAssertEqual(controller.badge, .none)
        XCTAssertEqual(controller.toolTip, Strings.Menu.statusItemToolTip)
    }

    func testToolTipCombinesActivityAndHealth() {
        let controller = makeController()
        _ = controller.makeMenu()
        controller.update(health: StatusItemHealth(hooks: .notInstalled, server: .running, port: 53_777))
        controller.update(appearance: .standard, lanes: [AgentLane(mascot: .jarvis, state: .working), AgentLane(mascot: .ultron, state: .inactive)])
        XCTAssertEqual(
            controller.toolTip,
            Strings.Menu.toolTip(status: "JARVIS: Trabalhando\(Strings.Menu.statusSeparator)\(Strings.Menu.hooksMissingToolTip)")
        )
    }

    func testOpeningTheMenuAsksTheAppToRereadHealth() {
        let calls = CallLog()
        let controller = makeController(calls: calls)
        let menu = controller.makeMenu()
        controller.menuWillOpen(menu)
        XCTAssertEqual(calls.entries, ["refresh"])
    }

    func testRealSocketFailureBecomesAFriendlyCause() {
        XCTAssertEqual(Strings.serverFailureCause("POSIXErrorCode(rawValue: 48): Address already in use"), "a porta já está em uso por outro programa")
        XCTAssertEqual(Strings.serverFailureCause("algo diferente"), "algo diferente")
    }
}

@MainActor
final class CallLog {
    private(set) var entries: [String] = []

    func add(_ entry: String) {
        entries.append(entry)
    }
}
