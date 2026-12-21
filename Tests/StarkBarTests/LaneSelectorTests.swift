import AppKit
import XCTest
@testable import StarkBarCore

final class LaneSelectorTests: XCTestCase {
    private let order = MascotKind.allCases
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    private func lane(_ mascot: MascotKind, _ state: AssistantState, at seconds: TimeInterval? = nil) -> AgentLane {
        AgentLane(mascot: mascot, state: state, lastActivityAt: seconds.map { base.addingTimeInterval($0) })
    }

    func testEveryVisibleLaneFitsUpToTheLimit() {
        let lanes = [lane(.jarvis, .working), lane(.ultron, .idle), lane(.friday, .thinking), lane(.edith, .inactive)]
        XCTAssertEqual(LaneSelector.select(from: lanes, order: order), [.jarvis, .friday])
        XCTAssertEqual(LaneSelector.select(from: [], order: order), [])
    }

    func testPriorityWaitingThenErrorThenWorkingThenThinkingThenTheRest() {
        let lanes = [
            lane(.jarvis, .completed), lane(.ultron, .thinking), lane(.friday, .working),
            lane(.edith, .error), lane(.vision, .waiting)
        ]
        XCTAssertEqual(LaneSelector.select(from: lanes, order: order), [.ultron, .friday, .edith, .vision])
        XCTAssertEqual(LaneSelector.select(from: lanes, order: order, limit: 2), [.edith, .vision])
        XCTAssertEqual(LaneSelector.select(from: lanes, order: order, limit: 1), [.vision])
        XCTAssertEqual(LaneSelector.select(from: lanes, order: order, limit: 0), [])
    }

    func testTieGoesToTheMostRecentActivityThenToTheChosenOrder() {
        let lanes = [
            lane(.jarvis, .working, at: 1), lane(.ultron, .working, at: 5), lane(.friday, .working, at: 3),
            lane(.edith, .working, at: 4), lane(.vision, .working, at: 2)
        ]
        XCTAssertEqual(LaneSelector.select(from: lanes, order: order), [.ultron, .friday, .edith, .vision].sorted { order.firstIndex(of: $0)! < order.firstIndex(of: $1)! })
        XCTAssertEqual(LaneSelector.select(from: lanes, order: order, limit: 2), [.ultron, .edith])

        let untimed = MascotKind.allCases.map { lane($0, .thinking) }
        XCTAssertEqual(LaneSelector.select(from: untimed, order: [.vision, .edith, .friday, .ultron, .jarvis]), [.vision, .edith, .friday, .ultron])
    }

    func testResultFollowsTheChosenOrderNotThePriority() {
        let lanes = [lane(.jarvis, .thinking), lane(.vision, .waiting)]
        XCTAssertEqual(LaneSelector.select(from: lanes, order: [.vision, .jarvis, .ultron, .friday, .edith]), [.vision, .jarvis])
        XCTAssertEqual(LaneSelector.select(from: lanes, order: order), [.jarvis, .vision])
    }

    func testIdleLanesPresentedWhenIdleCompeteLast() {
        var idle = lane(.jarvis, .idle)
        idle.presentsWhenIdle = true
        let lanes = [idle, lane(.ultron, .working), lane(.friday, .working), lane(.edith, .working), lane(.vision, .working)]
        XCTAssertEqual(LaneSelector.select(from: lanes, order: order), [.ultron, .friday, .edith, .vision])
    }

    func testLaneBuilderCarriesTheMostRecentActivity() {
        let sessions = [
            AgentSession(source: .claudeCode, sessionID: "a", state: .working, lastActivityAt: base),
            AgentSession(source: .claudeCode, sessionID: "b", state: .thinking, lastActivityAt: base.addingTimeInterval(9)),
            AgentSession(source: .codex, sessionID: "c", state: .waiting, lastActivityAt: base.addingTimeInterval(3), waitingSince: base)
        ]
        let lanes = LaneBuilder.lanes(from: sessions, thresholds: StarkBarPreferences.standard.urgencyThresholds, now: base.addingTimeInterval(10))
        XCTAssertEqual(lanes.count, 5)
        XCTAssertEqual(lanes.first { $0.mascot == .jarvis }?.lastActivityAt, base.addingTimeInterval(9))
        XCTAssertEqual(lanes.first { $0.mascot == .friday }?.state, .waiting)
        XCTAssertNil(lanes.first { $0.mascot == .vision }?.lastActivityAt)
    }
}

@MainActor
final class DynamicWidthTests: XCTestCase {
    private func lanes(_ active: [MascotKind], state: AssistantState = .working) -> [AgentLane] {
        MascotKind.allCases.map { AgentLane(mascot: $0, state: active.contains($0) ? state : .inactive) }
    }

    private func hiddenIdle() -> TouchBarAppearance {
        var preferences = StarkBarPreferences()
        preferences.bar.idleStyle = .ocultos
        return TouchBarAppearance(preferences: preferences)
    }

    func testWidthFollowsTheNumberOfVisibleLanes() {
        let sizes = (0...6).map { TouchBarStatusView.preferredSize(forVisibleLanes: $0).width }
        XCTAssertEqual(sizes, [34, 34, 68, 102, 136, 148.5, 148])
        XCTAssertEqual(TouchBarStatusView.preferredSize.width, 148.5)
    }

    func testStatusViewResizesAsLanesAppearAndDisappearWhenIdleAgentsAreHidden() {
        let status = TouchBarStatusView()
        status.apply(appearance: hiddenIdle(), reducesMotion: true)
        XCTAssertEqual(status.intrinsicContentSize.width, 34)
        status.apply(lanes: lanes([.jarvis]), reducesMotion: true)
        XCTAssertEqual(status.intrinsicContentSize.width, 34)
        XCTAssertEqual(status.frame.width, 34)
        status.apply(lanes: lanes([.jarvis, .friday, .vision]), reducesMotion: true)
        XCTAssertEqual(status.visibleMascots, [.jarvis, .friday, .vision])
        XCTAssertEqual(status.intrinsicContentSize.width, 102)
        XCTAssertEqual(status.frame.width, 102)
        status.apply(lanes: lanes(MascotKind.allCases), reducesMotion: true)
        XCTAssertEqual(status.visibleMascots, MascotKind.allCases)
        XCTAssertEqual(status.intrinsicContentSize.width, 148.5)
        status.apply(lanes: lanes([.edith]), reducesMotion: true)
        XCTAssertEqual(status.intrinsicContentSize.width, 34)
    }

    func testAllModeKeepsEveryEnabledAgentOnTheBarAndShrinksTheSlots() {
        let status = TouchBarStatusView()
        status.apply(lanes: lanes([.jarvis]), reducesMotion: true)
        XCTAssertEqual(status.visibleMascots, MascotKind.allCases)
        XCTAssertEqual(status.intrinsicContentSize.width, 148.5)
        XCTAssertEqual(status.currentSlotLayout.side, 26.5)
        XCTAssertEqual(status.presentedMascots, MascotKind.allCases)
    }

    func testMoreThanFourActiveAreAllShownInAllMode() {
        let status = TouchBarStatusView()
        var all = lanes(MascotKind.allCases, state: .thinking)
        all[4].state = .waiting
        all[0].state = .completed
        status.apply(lanes: all, reducesMotion: true)
        XCTAssertEqual(status.visibleMascots, MascotKind.allCases)
        XCTAssertEqual(status.presentedMascots, status.visibleMascots)
        XCTAssertEqual(status.hologram(for: .jarvis)?.isPresented, true)
    }

    func testLimitModeShowsTheMostUrgentOnes() {
        var preferences = StarkBarPreferences()
        preferences.bar = BarPreferences(mode: .limitar, limit: 4)
        let status = TouchBarStatusView()
        status.apply(appearance: TouchBarAppearance(preferences: preferences), reducesMotion: true)
        var all = lanes(MascotKind.allCases, state: .thinking)
        all[4].state = .waiting
        all[0].state = .completed
        status.apply(lanes: all, reducesMotion: true)
        XCTAssertEqual(status.visibleMascots, [.ultron, .friday, .edith, .vision])
        XCTAssertEqual(status.presentedMascots, status.visibleMascots)
        XCTAssertEqual(status.hologram(for: .jarvis)?.isPresented, false)
    }

    func testControllerReportsTheVisibleCountForBothBars() throws {
        var preferences = StarkBarPreferences()
        preferences.bar.idleStyle = .ocultos
        let controller = TouchBarController(accessibilityNotificationCenter: NotificationCenter())
        controller.apply(preferences: preferences)
        XCTAssertEqual(controller.visibleLaneCount, 0)
        controller.update(lanes: lanes([.jarvis, .ultron, .edith]))
        XCTAssertEqual(controller.visibleLaneCount, 3)
        let item = try XCTUnwrap(controller.touchBar(controller.globalTouchBar, makeItemForIdentifier: TouchBarController.statusItemIdentifier))
        XCTAssertEqual((item.view as? TouchBarStatusView)?.intrinsicContentSize.width, 102)
        controller.update(lanes: lanes(MascotKind.allCases))
        XCTAssertEqual(controller.visibleLaneCount, 5)
        XCTAssertEqual((item.view as? TouchBarStatusView)?.intrinsicContentSize.width, 148.5)
    }

    func testControllerShowsEveryEnabledAgentByDefault() {
        let controller = TouchBarController(accessibilityNotificationCenter: NotificationCenter())
        controller.update(lanes: lanes([.jarvis]))
        XCTAssertEqual(controller.visibleLaneCount, 5)
    }
}
