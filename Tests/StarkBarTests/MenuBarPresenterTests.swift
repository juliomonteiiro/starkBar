import AppKit
import XCTest
@testable import StarkBarCore

final class MenuBarModelTests: XCTestCase {
    private func lanes(_ states: [MascotKind: AssistantState]) -> [AgentLane] {
        MascotKind.allCases.map { AgentLane(mascot: $0, state: states[$0] ?? .inactive) }
    }

    func testListsEveryAgentInThePreferredOrder() {
        var preferences = StarkBarPreferences()
        preferences.appearance.agentOrder = [.vision, .edith, .friday, .ultron, .jarvis]
        let model = MenuBarModel(lanes: lanes([:]), preferences: preferences)
        XCTAssertEqual(model.agents.map(\.mascot), [.vision, .edith, .friday, .ultron, .jarvis])
    }

    func testBadgeCountsOnlyEnabledAgentsThatAreActive() {
        var preferences = StarkBarPreferences()
        preferences.setEnabled(.ultron, false)
        let model = MenuBarModel(
            lanes: lanes([.jarvis: .working, .ultron: .working, .friday: .waiting, .edith: .idle, .vision: .completed]),
            preferences: preferences
        )
        XCTAssertEqual(model.activeCount, 3)
        XCTAssertEqual(model.badgeText, "3")
        XCTAssertEqual(model.agents.filter(\.isActive).map(\.mascot), [.jarvis, .friday, .vision])
    }

    func testNoBadgeAndAnIdleSummaryWhenNothingIsActive() {
        let model = MenuBarModel(lanes: lanes([.jarvis: .idle]), preferences: StarkBarPreferences())
        XCTAssertNil(model.badgeText)
        XCTAssertEqual(model.summary, Strings.Presentation.MenuBar.noAgentsActive)
        XCTAssertEqual(model.toolTip, Strings.Presentation.MenuBar.toolTip)
    }

    func testSummaryUsesCustomNamesAndPortugueseStates() {
        var preferences = StarkBarPreferences()
        preferences[agent: .jarvis].displayName = "Claude"
        let model = MenuBarModel(lanes: lanes([.jarvis: .working, .ultron: .waiting]), preferences: preferences)
        XCTAssertEqual(model.summary, Strings.Menu.statusLine([("Claude", .working), ("ULTRON", .waiting)]))
        XCTAssertTrue(model.toolTip.contains("Claude"))
        XCTAssertTrue(model.accessibilityLabel.contains(Strings.Presentation.MenuBar.badgeAccessibility(activeCount: 2)))
    }

    func testAgentTitleShowsStateAndFlags() {
        var preferences = StarkBarPreferences()
        preferences[agent: .jarvis].isMuted = true
        preferences[agent: .jarvis].isPaused = true
        preferences.setEnabled(.vision, false)
        let model = MenuBarModel(lanes: lanes([.jarvis: .working, .vision: .working]), preferences: preferences)
        let jarvis = model.agents.first { $0.mascot == .jarvis }
        XCTAssertEqual(
            jarvis?.title,
            "JARVIS — \(Strings.AgentStates.title(.working)) (\(Strings.Presentation.MenuBar.pausedSuffix), \(Strings.Presentation.MenuBar.mutedSuffix))"
        )
        let vision = model.agents.first { $0.mascot == .vision }
        XCTAssertTrue(vision?.title.contains(Strings.Presentation.MenuBar.disabledSuffix) == true)
        XCTAssertEqual(vision?.isActive, false)
    }

    func testActionTitlesFlipWithTheCurrentFlags() {
        var preferences = StarkBarPreferences()
        preferences[agent: .jarvis].isMuted = true
        preferences[agent: .jarvis].tapAction = .none
        let jarvis = MenuBarModel(lanes: lanes([:]), preferences: preferences).agents.first { $0.mascot == .jarvis }
        XCTAssertEqual(jarvis?.muteActionTitle, Strings.Presentation.MenuBar.unmute)
        XCTAssertEqual(jarvis?.pauseActionTitle, Strings.Presentation.MenuBar.pause)
        XCTAssertNil(jarvis?.primaryActionTitle)
    }
}

@MainActor
final class MenuBarPresenterTests: XCTestCase {
    private func makePresenter(preferences: StarkBarPreferences = StarkBarPreferences()) -> MenuBarPresenter {
        let presenter = MenuBarPresenter()
        presenter.apply(preferences: preferences)
        return presenter
    }

    private func titles(_ menu: NSMenu) -> [String] {
        menu.items.map { $0.isSeparatorItem ? "-" : $0.title }
    }

    func testMenuHasSummaryOneEntryPerAgentAndDiagnostics() {
        let presenter = makePresenter()
        presenter.update(lanes: [AgentLane(mascot: .jarvis, state: .working)])
        let menu = presenter.makeMenu(for: presenter.model)
        XCTAssertEqual(menu.items.count, 1 + 1 + MascotKind.allCases.count + 1 + 1 + 1)
        XCTAssertEqual(menu.items.first?.title, presenter.model.summary)
        XCTAssertEqual(menu.items.last?.title, Strings.Presentation.MenuBar.openDiagnostics)
        let agentTitles = presenter.model.agents.map(\.title)
        XCTAssertEqual(Array(titles(menu).dropFirst(2).prefix(MascotKind.allCases.count)), agentTitles)
    }

    func testEnabledAgentsExposeTheirActionsAndDisabledOnesDoNot() throws {
        var preferences = StarkBarPreferences()
        preferences.setEnabled(.vision, false)
        preferences[agent: .jarvis].tapAction = .focusApp
        let presenter = makePresenter(preferences: preferences)
        let menu = presenter.makeMenu(for: presenter.model)

        let jarvis = try XCTUnwrap(menu.items.first { $0.title.hasPrefix("JARVIS") })
        let submenu = try XCTUnwrap(jarvis.submenu)
        XCTAssertEqual(titles(submenu), [
            Strings.TapActions.name(.focusApp), "-",
            Strings.Presentation.MenuBar.mute,
            Strings.Presentation.MenuBar.pause,
            Strings.Presentation.MenuBar.openPreferences
        ])

        let vision = try XCTUnwrap(menu.items.first { $0.title.hasPrefix("VISION") })
        XCTAssertFalse(vision.isEnabled)
        XCTAssertNil(vision.submenu)
    }

    func testActionsMatchingTheConfiguredTapAreNotDuplicated() throws {
        var preferences = StarkBarPreferences()
        preferences[agent: .ultron].tapAction = .toggleMute
        let presenter = makePresenter(preferences: preferences)
        let menu = presenter.makeMenu(for: presenter.model)
        let submenu = try XCTUnwrap(menu.items.first { $0.title.hasPrefix("ULTRON") }?.submenu)
        XCTAssertEqual(titles(submenu), [
            Strings.TapActions.name(.toggleMute), "-",
            Strings.Presentation.MenuBar.pause,
            Strings.Presentation.MenuBar.openPreferences
        ])
    }

    func testAgentWithoutTapActionStartsDirectlyWithTheExtras() throws {
        var preferences = StarkBarPreferences()
        preferences[agent: .jarvis].tapAction = TapAction.none
        let presenter = makePresenter(preferences: preferences)
        let submenu = try XCTUnwrap(presenter.makeMenu(for: presenter.model).items.first { $0.title.hasPrefix("JARVIS") }?.submenu)
        XCTAssertEqual(submenu.items.first?.title, Strings.Presentation.MenuBar.mute)
    }

    private func invoke(_ item: NSMenuItem) throws {
        let action = try XCTUnwrap(item.action)
        let target = try XCTUnwrap(item.target)
        _ = target.perform(action, with: item)
    }

    func testConfiguredActionUsesTheSameTapDispatchAsTheHolograms() throws {
        var preferences = StarkBarPreferences()
        preferences[agent: .friday].tapAction = .focusApp
        let presenter = makePresenter(preferences: preferences)
        var taps: [MascotKind] = []
        presenter.onTap = { taps.append($0) }
        let submenu = try XCTUnwrap(presenter.makeMenu(for: presenter.model).items.first { $0.title.hasPrefix("FRIDAY") }?.submenu)
        try invoke(try XCTUnwrap(submenu.items.first))
        XCTAssertEqual(taps, [.friday])
    }

    func testExtraActionsAndDiagnosticsAreDispatched() throws {
        let presenter = makePresenter()
        var actions: [(MascotKind, TapAction)] = []
        var diagnostics = 0
        presenter.onAgentAction = { actions.append(($0, $1)) }
        presenter.onOpenDiagnostics = { diagnostics += 1 }
        let menu = presenter.makeMenu(for: presenter.model)
        let submenu = try XCTUnwrap(menu.items.first { $0.title.hasPrefix("EDITH") }?.submenu)
        for item in submenu.items where !item.isSeparatorItem && item.title != Strings.TapActions.name(.focusApp) {
            try invoke(item)
        }
        try invoke(try XCTUnwrap(menu.items.last))
        XCTAssertEqual(actions.map(\.0), [.edith, .edith, .edith])
        XCTAssertEqual(actions.map(\.1), [.toggleMute, .togglePause, .openPreferences])
        XCTAssertEqual(diagnostics, 1)
    }

    func testPresenterStaysAfterIdleAndReportsItsSurface() {
        let presenter = makePresenter()
        XCTAssertEqual(presenter.surface, .barraDeMenus)
        XCTAssertTrue(presenter.staysPresentWhenIdle)
        XCTAssertFalse(presenter.isPresented)
    }

    func testIconIsAColoredRowOfDotsWithOneDotPerAgent() {
        let presenter = makePresenter()
        presenter.update(lanes: [AgentLane(mascot: .jarvis, state: .working)])
        let image = MenuBarPresenter.makeImage(for: presenter.model)
        XCTAssertEqual(image.size.height, 18)
        XCTAssertGreaterThan(image.size.width, CGFloat(MascotKind.allCases.count) * 6)
        XCTAssertFalse(image.isTemplate)
    }

    func testDotColorsDifferByAgentAndStateAndEveryStateHasAColor() {
        let working = MenuBarPresenter.dotColor(for: .jarvis, state: .working)
        let waiting = MenuBarPresenter.dotColor(for: .jarvis, state: .waiting)
        let other = MenuBarPresenter.dotColor(for: .ultron, state: .working)
        XCTAssertNotEqual(working, waiting)
        XCTAssertNotEqual(working, other)
    }
}
