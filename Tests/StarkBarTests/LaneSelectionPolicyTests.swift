import XCTest
@testable import StarkBarCore

final class LaneSelectionPolicyTests: XCTestCase {
    private let order = MascotKind.allCases
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    private func lane(
        _ mascot: MascotKind,
        _ state: AssistantState,
        at seconds: TimeInterval? = nil,
        enabled: Bool = true,
        idleVisible: Bool = false
    ) -> AgentLane {
        AgentLane(
            mascot: mascot,
            state: state,
            presentsWhenIdle: idleVisible,
            isEnabled: enabled,
            lastActivityAt: seconds.map { base.addingTimeInterval($0) }
        )
    }

    private func allLanes(_ states: [AssistantState]) -> [AgentLane] {
        zip(MascotKind.allCases, states).map { lane($0, $1) }
    }

    private func policy(
        mode: BarMode = .todos,
        limit: Int = 4,
        criterion: BarCriterion = .urgencia,
        pinned: Set<MascotKind> = [],
        idle: IdleStyle = .esmaecidos,
        order: [MascotKind]? = nil
    ) -> BarSelectionPolicy {
        BarSelectionPolicy(mode: mode, limit: limit, criterion: criterion, pinned: pinned, idleStyle: idle, order: order ?? self.order)
    }

    func testAllModeShowsEveryEnabledAgentAndDimsTheIdleOnes() {
        let lanes = allLanes([.working, .idle, .waiting, .inactive, .thinking])
        let selection = LaneSelector.select(lanes: lanes, policy: policy())
        XCTAssertEqual(selection.mascots, MascotKind.allCases)
        XCTAssertEqual(selection.shown.map(\.isDimmed), [false, true, false, true, false])
        XCTAssertEqual(selection.shown.map(\.reason), [.active, .idleDimmed, .active, .idleDimmed, .active])
        XCTAssertTrue(selection.hidden.isEmpty)
    }

    func testAllModeNeverHidesActiveAgentsEvenWithManyOfThem() {
        let selection = LaneSelector.select(lanes: allLanes(Array(repeating: .working, count: 5)), policy: policy())
        XCTAssertEqual(selection.mascots.count, 5)
        XCTAssertTrue(selection.shown.allSatisfy { !$0.isDimmed })
    }

    func testDisabledAgentsStayOutWithTheirReason() {
        var lanes = allLanes([.working, .working, .idle, .idle, .idle])
        lanes[1] = lane(.ultron, .working, enabled: false)
        let selection = LaneSelector.select(lanes: lanes, policy: policy(pinned: [.ultron]))
        XCTAssertFalse(selection.isShown(.ultron))
        XCTAssertEqual(selection.hiddenReason(of: .ultron), .disabled)
        XCTAssertEqual(AgentLane(mascot: .vision, state: .working).inactiveCopy.isEnabled, false)
    }

    func testHiddenIdleStyleDropsIdleAgentsExceptPinnedOnesAndLegacyIdlePresentation() {
        var lanes = allLanes([.working, .idle, .idle, .inactive, .idle])
        lanes[2] = lane(.friday, .idle, idleVisible: true)
        let selection = LaneSelector.select(lanes: lanes, policy: policy(pinned: [.vision], idle: .ocultos))
        XCTAssertEqual(selection.mascots, [.jarvis, .friday, .vision])
        XCTAssertEqual(selection.hiddenReason(of: .ultron), .idleHidden)
        XCTAssertEqual(selection.hiddenReason(of: .edith), .idleHidden)
        XCTAssertEqual(selection.shown.first { $0.mascot == .vision }?.reason, .pinned)
        XCTAssertEqual(selection.isDimmed(.vision), true)
    }

    func testLimitedUrgencyOrdersWaitingThenErrorThenWorkingThenThinkingThenRecent() {
        let lanes = [
            lane(.jarvis, .thinking, at: 9), lane(.ultron, .working, at: 1), lane(.friday, .error, at: 2),
            lane(.edith, .waiting, at: 3), lane(.vision, .working, at: 8)
        ]
        let two = LaneSelector.select(lanes: lanes, policy: policy(mode: .limitar, limit: 2))
        XCTAssertEqual(two.mascots, [.friday, .edith])
        XCTAssertEqual(two.shown.map(\.reason), [.priority(rank: 2), .priority(rank: 1)])
        let three = LaneSelector.select(lanes: lanes, policy: policy(mode: .limitar, limit: 3))
        XCTAssertEqual(three.mascots, [.friday, .edith, .vision])
        XCTAssertEqual(three.hiddenReason(of: .jarvis), .overLimit(limit: 3))
        XCTAssertEqual(three.hiddenReason(of: .ultron), .overLimit(limit: 3))
    }

    func testLimitedFixedOrderFollowsTheChosenAgentOrderAmongActiveOnes() {
        let customOrder: [MascotKind] = [.vision, .edith, .friday, .ultron, .jarvis]
        let lanes = allLanes([.working, .working, .waiting, .idle, .working])
        let selection = LaneSelector.select(
            lanes: lanes, policy: policy(mode: .limitar, limit: 2, criterion: .ordemFixa, order: customOrder)
        )
        XCTAssertEqual(selection.mascots, [.vision, .friday])
    }

    func testLimitedRecentCriterionPrefersTheLatestActivity() {
        let lanes = [
            lane(.jarvis, .thinking, at: 1), lane(.ultron, .waiting, at: 2), lane(.friday, .working, at: 30),
            lane(.edith, .working, at: 20), lane(.vision, .idle)
        ]
        let selection = LaneSelector.select(lanes: lanes, policy: policy(mode: .limitar, limit: 2, criterion: .recente))
        XCTAssertEqual(selection.mascots, [.friday, .edith])
    }

    func testPinnedAgentsAlwaysEnterAndConsumeTheLimit() {
        let lanes = allLanes([.idle, .working, .waiting, .working, .working])
        let selection = LaneSelector.select(lanes: lanes, policy: policy(mode: .limitar, limit: 2, pinned: [.jarvis]))
        XCTAssertEqual(selection.mascots, [.jarvis, .friday])
        XCTAssertEqual(selection.shown.first?.reason, .pinned)
        XCTAssertEqual(selection.hiddenReason(of: .ultron), .overLimit(limit: 2))

        let crowded = LaneSelector.select(
            lanes: lanes, policy: policy(mode: .limitar, limit: 1, pinned: [.jarvis, .edith, .vision])
        )
        XCTAssertEqual(crowded.mascots, [.jarvis, .edith, .vision])
        XCTAssertTrue(crowded.hidden.allSatisfy { $0.reason == .overLimit(limit: 1) })
    }

    func testLimitedModeFillsRemainingSlotsWithDimmedIdleAgentsOnlyWhenAllowed() {
        let lanes = allLanes([.working, .idle, .inactive, .idle, .idle])
        let dimmed = LaneSelector.select(lanes: lanes, policy: policy(mode: .limitar, limit: 3))
        XCTAssertEqual(dimmed.mascots, [.jarvis, .ultron, .friday])
        XCTAssertEqual(dimmed.shown.map(\.isDimmed), [false, true, true])
        let hidden = LaneSelector.select(lanes: lanes, policy: policy(mode: .limitar, limit: 3, idle: .ocultos))
        XCTAssertEqual(hidden.mascots, [.jarvis])
    }

    func testResultAlwaysFollowsTheAgentOrderAndIsDeterministic() {
        let customOrder: [MascotKind] = [.vision, .jarvis, .ultron, .friday, .edith]
        let lanes = allLanes([.thinking, .waiting, .working, .error, .idle])
        let first = LaneSelector.select(lanes: lanes, policy: policy(mode: .limitar, limit: 3, order: customOrder))
        let second = LaneSelector.select(lanes: Array(lanes.reversed()), policy: policy(mode: .limitar, limit: 3, order: customOrder))
        XCTAssertEqual(first, second)
        XCTAssertEqual(first.mascots, [.ultron, .friday, .edith].sorted { customOrder.firstIndex(of: $0)! < customOrder.firstIndex(of: $1)! })
    }

    func testPolicyBuiltFromPreferencesSanitizesTheLimitAndFollowsTheOrder() {
        var preferences = StarkBarPreferences()
        preferences.bar = BarPreferences(mode: .limitar, limit: 99, criterion: .recente, pinned: [.edith], idleStyle: .ocultos, effectsIntensityPercent: 10)
        preferences.appearance.agentOrder = [.vision, .edith, .friday, .ultron, .jarvis]
        let built = BarSelectionPolicy(preferences: preferences)
        XCTAssertEqual(built.limit, 8)
        XCTAssertEqual(built.order, [.vision, .edith, .friday, .ultron, .jarvis])
        XCTAssertEqual(built.pinned, [.edith])
        XCTAssertEqual(built.mode, .limitar)
    }

    func testLaneBuilderCountsSessionsPerAgent() {
        let sessions = [
            AgentSession(source: .claudeCode, sessionID: "a", state: .working, lastActivityAt: base),
            AgentSession(source: .claudeCode, sessionID: "b", state: .thinking, lastActivityAt: base)
        ]
        let lanes = LaneBuilder.lanes(from: sessions, thresholds: .standard, now: base)
        XCTAssertEqual(lanes.first { $0.mascot == .jarvis }?.sessionCount, 2)
        XCTAssertEqual(lanes.first { $0.mascot == .jarvis }?.concurrentUnitCount, 2)
        XCTAssertEqual(lanes.first { $0.mascot == .ultron }?.sessionCount, 0)
        XCTAssertEqual(lanes.first { $0.mascot == .ultron }?.concurrentUnitCount, 0)
    }
}

final class BarSlotLayoutTests: XCTestCase {
    func testNaturalSlotsKeepTheOriginalWidthsUpToFourAgents() {
        let widths = (0...4).map { BarSlotLayout.make(forCount: $0).width }
        XCTAssertEqual(widths, [34, 34, 68, 102, 136])
        XCTAssertTrue((0...4).allSatisfy { !BarSlotLayout.make(forCount: $0).isCompressed })
    }

    func testFiveAgentsShrinkTheSlotInsteadOfHidingAnyone() {
        let layout = BarSlotLayout.make(forCount: 5)
        XCTAssertTrue(layout.isCompressed)
        XCTAssertEqual(layout.side, 26.5)
        XCTAssertEqual(layout.spacing, BarSlotLayout.compactSpacing)
        XCTAssertLessThanOrEqual(layout.width, BarSlotLayout.widthBudget)
        XCTAssertEqual(layout.originX(at: 0), BarSlotLayout.edgeInset)
        XCTAssertEqual(layout.originX(at: 4) + layout.side + BarSlotLayout.edgeInset, layout.width)
    }

    func testSlotsNeverShrinkBelowTheMinimumAndWidthKeepsGrowingInsteadOfHiding() {
        let eight = BarSlotLayout.make(forCount: 8)
        XCTAssertEqual(eight.side, BarSlotLayout.minimumSide)
        let sides = (1...8).map { BarSlotLayout.make(forCount: $0).side }
        XCTAssertEqual(sides, sides.sorted(by: >))
        XCTAssertEqual(BarSlotLayout.make(forCount: 5).scale, 26.5 / 30)
    }
}
