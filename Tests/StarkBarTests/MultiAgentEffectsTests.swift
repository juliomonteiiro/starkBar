import AppKit
import XCTest
@testable import StarkBarCore

final class MultiAgentEffectsPlanTests: XCTestCase {
    private let order = MascotKind.allCases

    private func lane(
        _ mascot: MascotKind,
        _ state: AssistantState,
        sessions: Int = 0,
        subagents: Int = 0,
        urgency: WaitUrgency = .calm
    ) -> AgentLane {
        AgentLane(mascot: mascot, state: state, subagentCount: subagents, sessionCount: sessions, urgency: urgency)
    }

    private func plan(_ lanes: [AgentLane], intensity: Double = 1, reduces: Bool = false) -> MultiAgentEffectsPlan {
        let selection = LaneSelector.select(lanes: lanes, policy: BarSelectionPolicy())
        return MultiAgentEffectsPlan.make(
            lanes: lanes, selection: selection, context: EffectsContext(intensity: intensity, reducesMotion: reduces)
        )
    }

    private var mixed: [AgentLane] {
        [
            lane(.jarvis, .working, sessions: 2, subagents: 1),
            lane(.ultron, .thinking, sessions: 1),
            lane(.friday, .waiting, sessions: 1, urgency: .attention),
            lane(.edith, .error, sessions: 1),
            lane(.vision, .idle)
        ]
    }

    func testZeroIntensityProducesNoVisualEffectAtAll() {
        let result = plan(mixed, intensity: 0)
        XCTAssertTrue(result.isNeutral)
        XCTAssertTrue(result.links.isEmpty)
        XCTAssertTrue(result.agents.values.allSatisfy { $0.alert == nil && $0.badge == nil && $0.emphasisScale == 1 && $0.glowAlpha == 0 })
        XCTAssertEqual(result.activeAgentCount, 4)
        XCTAssertFalse(MultiAgentEffectsPlan.shouldPulseOnTransition(from: .idle, to: .working, context: .off))
    }

    func testNonFiniteOrOutOfRangeIntensityIsClamped() {
        XCTAssertEqual(EffectsContext(intensity: 7, reducesMotion: false).intensity, 1)
        XCTAssertEqual(EffectsContext(intensity: -3, reducesMotion: false).intensity, 0)
        XCTAssertEqual(EffectsContext(intensity: .nan, reducesMotion: false).intensity, 0)
    }

    func testActiveAgentsGrowAndGlowWhileIdleOnesStayDiscreet() throws {
        let result = plan(mixed)
        let active = try XCTUnwrap(result.agents[.jarvis])
        let idle = try XCTUnwrap(result.agents[.vision])
        XCTAssertEqual(active.emphasisScale, 1.06, accuracy: 0.0001)
        XCTAssertGreaterThan(active.glowAlpha, 0)
        XCTAssertEqual(active.viewAlpha, 1)
        XCTAssertLessThan(idle.emphasisScale, 1)
        XCTAssertEqual(idle.glowAlpha, 0)
        XCTAssertEqual(idle.viewAlpha, MultiAgentEffectsPlan.dimmedAlpha)
        XCTAssertNil(idle.alert)
    }

    func testIntensityScalesEveryEffectLinearly() throws {
        let half = plan(mixed, intensity: 0.5)
        let full = plan(mixed, intensity: 1)
        XCTAssertEqual(try XCTUnwrap(half.agents[.jarvis]).emphasisScale, 1.03, accuracy: 0.0001)
        XCTAssertLessThan(try XCTUnwrap(half.agents[.friday]?.alert).opacity, try XCTUnwrap(full.agents[.friday]?.alert).opacity)
        XCTAssertLessThan(try XCTUnwrap(half.links.first).opacity, try XCTUnwrap(full.links.first).opacity)
    }

    func testWaitingAndErrorAlertsHaveDistinctColorAndRhythm() throws {
        let result = plan(mixed)
        let waiting = try XCTUnwrap(result.agents[.friday]?.alert)
        let error = try XCTUnwrap(result.agents[.edith]?.alert)
        XCTAssertEqual(waiting.kind, .waiting)
        XCTAssertEqual(error.kind, .error)
        XCTAssertNotEqual(waiting.pulsePeriod, error.pulsePeriod)
        XCTAssertNotEqual(AlertKind.waiting.tint, AlertKind.error.tint)
        XCTAssertNil(result.agents[.jarvis]?.alert)
        XCTAssertNil(result.agents[.ultron]?.alert)
    }

    func testWaitingPulseQuickensWithUrgency() throws {
        let periods = try [WaitUrgency.calm, .attention, .urgent].map { urgency -> TimeInterval in
            let result = plan([lane(.jarvis, .waiting, sessions: 1, urgency: urgency)])
            return try XCTUnwrap(result.agents[.jarvis]?.alert?.pulsePeriod)
        }
        XCTAssertEqual(periods, periods.sorted(by: >))
        XCTAssertEqual(Set(periods).count, 3)
    }

    func testReducedMotionKeepsAStaticAlertAndDropsMovement() throws {
        let still = plan(mixed, reduces: true)
        let alert = try XCTUnwrap(still.agents[.friday]?.alert)
        XCTAssertNil(alert.pulsePeriod)
        XCTAssertFalse(alert.isAnimated)
        XCTAssertTrue(still.links.allSatisfy { !$0.isAnimated })
        XCTAssertEqual(try XCTUnwrap(still.agents[.jarvis]).emphasisScale, 1.03, accuracy: 0.0001)
        let moving = try XCTUnwrap(plan(mixed).agents[.friday]?.alert)
        XCTAssertLessThan(alert.opacity, moving.opacity)
        XCTAssertFalse(MultiAgentEffectsPlan.shouldPulseOnTransition(from: .idle, to: .error, context: EffectsContext(intensity: 1, reducesMotion: true)))
    }

    func testBadgeCountsSessionsPlusSubagentsOnlyWhenThereIsMoreThanOne() {
        let result = plan([
            lane(.jarvis, .working, sessions: 2, subagents: 3),
            lane(.ultron, .working, sessions: 1),
            lane(.friday, .working, sessions: 1, subagents: 1),
            lane(.edith, .idle, sessions: 2)
        ])
        XCTAssertEqual(result.agents[.jarvis]?.badge, 5)
        XCTAssertNil(result.agents[.ultron]?.badge)
        XCTAssertEqual(result.agents[.friday]?.badge, 2)
        XCTAssertNil(result.agents[.edith]?.badge)
        XCTAssertEqual(result.concurrentUnitCount, 5 + 1 + 2)
    }

    func testLinksOnlyJoinAdjacentActiveAgents() {
        let lanes = [
            lane(.jarvis, .working), lane(.ultron, .thinking), lane(.friday, .idle),
            lane(.edith, .working), lane(.vision, .waiting)
        ]
        let result = plan(lanes)
        XCTAssertEqual(result.links.map { [$0.from, $0.to] }, [[.jarvis, .ultron], [.edith, .vision]])
        XCTAssertTrue(result.isMultiAgent)
        XCTAssertEqual(result.activeAgentCount, 4)

        let single = plan([lane(.jarvis, .working), lane(.ultron, .idle), lane(.friday, .working)])
        XCTAssertTrue(single.links.isEmpty)
        XCTAssertTrue(single.isMultiAgent)
        XCTAssertFalse(plan([lane(.jarvis, .working)]).isMultiAgent)
    }

    func testTransitionPulseRule() {
        let context = EffectsContext.full
        XCTAssertTrue(MultiAgentEffectsPlan.shouldPulseOnTransition(from: .idle, to: .working, context: context))
        XCTAssertTrue(MultiAgentEffectsPlan.shouldPulseOnTransition(from: .working, to: .idle, context: context))
        XCTAssertTrue(MultiAgentEffectsPlan.shouldPulseOnTransition(from: .working, to: .waiting, context: context))
        XCTAssertFalse(MultiAgentEffectsPlan.shouldPulseOnTransition(from: .working, to: .working, context: context))
        XCTAssertFalse(MultiAgentEffectsPlan.shouldPulseOnTransition(from: .idle, to: .inactive, context: context))
        XCTAssertFalse(MultiAgentEffectsPlan.shouldPulseOnTransition(from: nil, to: .inactive, context: context))
    }
}

@MainActor
final class SteadyMotion: MotionPreferenceProviding {
    var reducesMotion = false
}

@MainActor
final class MultiAgentEffectsViewTests: XCTestCase {
    private let motion = SteadyMotion()

    override func setUpWithError() throws {
        try GraphicalSession.require()
    }

    private func makeStatus() -> TouchBarStatusView {
        var environment = HologramEnvironment.system
        environment.motion = motion
        return TouchBarStatusView(environment: environment)
    }

    private func appearance(
        intensity: Int = 100,
        mode: BarMode = .todos,
        limit: Int = 4,
        idle: IdleStyle = .esmaecidos
    ) -> TouchBarAppearance {
        var preferences = StarkBarPreferences()
        preferences.bar = BarPreferences(mode: mode, limit: limit, idleStyle: idle, effectsIntensityPercent: intensity)
        return TouchBarAppearance(preferences: preferences)
    }

    private func attached(_ status: TouchBarStatusView) -> NSWindow {
        let size = TouchBarStatusView.preferredSize
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = status
        status.frame = NSRect(origin: .zero, size: size)
        return window
    }

    private func lanes(_ states: [AssistantState], sessions: Int = 1, subagents: Int = 0) -> [AgentLane] {
        zip(MascotKind.allCases, states).map { mascot, state in
            AgentLane(
                mascot: mascot,
                state: state,
                subagentCount: state.isVisibleOnTouchBar ? subagents : 0,
                sessionCount: state.isVisibleOnTouchBar ? sessions : 0,
                urgency: state == .waiting ? .urgent : .calm
            )
        }
    }

    private func hologramLayerCount(_ status: TouchBarStatusView) -> Int {
        MascotKind.allCases.compactMap { status.hologram(for: $0)?.allLayers.count }.reduce(0, +)
    }

    func testAllFiveAgentsStayVisibleWithReducedSlots() throws {
        let status = makeStatus()
        let window = attached(status)
        status.apply(lanes: lanes(Array(repeating: .working, count: 5)), reducesMotion: false)

        XCTAssertEqual(status.visibleMascots, MascotKind.allCases)
        XCTAssertEqual(status.presentedMascots, MascotKind.allCases)
        XCTAssertEqual(status.intrinsicContentSize.width, 148.5)
        XCTAssertEqual(status.currentSlotLayout.side, 26.5)
        let frames = MascotKind.allCases.compactMap { status.hologram(for: $0)?.frame }
        XCTAssertEqual(frames.count, 5)
        for (left, right) in zip(frames, frames.dropFirst()) {
            XCTAssertLessThan(left.midX, right.midX)
        }
        XCTAssertTrue(frames.allSatisfy { $0.minX >= 0 && $0.maxX <= status.frame.width + 1 })
        _ = window
    }

    func testIdleAgentsAreDimmedAndSmallerAndHiddenWhenAsked() throws {
        let status = makeStatus()
        let window = attached(status)
        status.apply(appearance: appearance(), reducesMotion: true)
        status.apply(lanes: lanes([.working, .idle, .inactive, .idle, .idle]), reducesMotion: true)
        XCTAssertEqual(status.visibleMascots.count, 5)
        let active = try XCTUnwrap(status.hologram(for: .jarvis))
        let idle = try XCTUnwrap(status.hologram(for: .ultron))
        XCTAssertEqual(active.alphaValue, 1)
        XCTAssertEqual(idle.alphaValue, MultiAgentEffectsPlan.dimmedAlpha)
        XCTAssertGreaterThan(try XCTUnwrap(active.layer).sublayerTransform.m11, 1)
        XCTAssertLessThan(try XCTUnwrap(idle.layer).sublayerTransform.m11, 1)
        XCTAssertEqual(status.effectsLayers.visibleGlowMascots, [.jarvis])

        status.apply(appearance: appearance(idle: .ocultos), reducesMotion: true)
        XCTAssertEqual(status.visibleMascots, [.jarvis])
        XCTAssertEqual(status.presentedMascots, [.jarvis])
        XCTAssertEqual(status.intrinsicContentSize.width, 34)
        _ = window
    }

    func testLimitModeAppliesTheLimitAndReportsWhoIsLeftOut() {
        let status = makeStatus()
        let window = attached(status)
        status.apply(appearance: appearance(mode: .limitar, limit: 2), reducesMotion: true)
        status.apply(lanes: lanes([.thinking, .waiting, .working, .error, .idle]), reducesMotion: true)
        XCTAssertEqual(status.visibleMascots, [.ultron, .edith])
        XCTAssertEqual(status.currentSelection.hiddenReason(of: .jarvis), .overLimit(limit: 2))
        XCTAssertEqual(status.intrinsicContentSize.width, 68)
        _ = window
    }

    func testZeroIntensityLeavesNoEffectLayerVisibleOrAnimating() {
        let status = makeStatus()
        let window = attached(status)
        status.apply(appearance: appearance(intensity: 0))
        status.apply(lanes: lanes([.working, .thinking, .waiting, .error, .idle], sessions: 2, subagents: 2), reducesMotion: false)

        XCTAssertTrue(status.currentEffectsPlan.isNeutral)
        XCTAssertTrue(status.effectsLayers.visibleAlertMascots.isEmpty)
        XCTAssertTrue(status.effectsLayers.visibleBadgeMascots.isEmpty)
        XCTAssertEqual(status.effectsLayers.visibleLinkCount, 0)
        XCTAssertEqual(status.effectsAnimationCount, 0)
        XCTAssertEqual(status.hologram(for: .jarvis)?.frame.width, status.currentSlotLayout.side)
        XCTAssertEqual(status.hologram(for: .jarvis)?.layer?.sublayerTransform.m11, 1)
        XCTAssertTrue(status.effectsLayers.visibleGlowMascots.isEmpty)
        _ = window
    }

    func testAlertsBadgesAndLinksAppearAndAnimateForMultipleAgents() throws {
        let status = makeStatus()
        let window = attached(status)
        status.apply(lanes: lanes([.working, .thinking, .waiting, .error, .idle], sessions: 2, subagents: 1), reducesMotion: false)

        XCTAssertEqual(status.effectsLayers.visibleAlertMascots, [.friday, .edith])
        XCTAssertEqual(status.effectsLayers.visibleBadgeMascots, [.jarvis, .ultron, .friday, .edith])
        XCTAssertEqual(status.effectsLayers.visibleLinkCount, 3)
        XCTAssertGreaterThan(status.effectsAnimationCount, 0)
        XCTAssertEqual(status.activeAgentCount, 4)
        XCTAssertEqual(status.concurrentUnitCount, 12)
        let badge = try XCTUnwrap(status.effectsLayers.alertLayers(for: .jarvis)?.badgeText.string as? String)
        XCTAssertEqual(badge, "3")
        _ = window
    }

    func testReducedMotionKeepsStaticAlertsButNoEffectAnimation() {
        let status = makeStatus()
        let window = attached(status)
        status.apply(lanes: lanes([.working, .thinking, .waiting, .error, .idle]), reducesMotion: true)
        XCTAssertEqual(status.effectsLayers.visibleAlertMascots, [.friday, .edith])
        XCTAssertEqual(status.effectsAnimationCount, 0)
        XCTAssertGreaterThan(status.effectsLayers.visibleLinkCount, 0)

        status.apply(lanes: lanes([.working, .thinking, .waiting, .error, .idle]), reducesMotion: false)
        status.refreshMotion(reducesMotion: false)
        XCTAssertGreaterThan(status.effectsAnimationCount, 0)
        status.refreshMotion(reducesMotion: true)
        XCTAssertEqual(status.effectsAnimationCount, 0)
        _ = window
    }

    func testLayerCountStaysStableAcrossManyUpdates() {
        let status = makeStatus()
        let window = attached(status)
        status.apply(lanes: lanes(Array(repeating: .inactive, count: 5)), reducesMotion: false)
        let effectLayers = status.effectsLayerCount
        let hologramLayers = hologramLayerCount(status)
        let scenarios: [[AssistantState]] = [
            [.working, .working, .working, .working, .working],
            [.waiting, .idle, .error, .thinking, .completed],
            [.inactive, .inactive, .inactive, .inactive, .inactive],
            [.thinking, .waiting, .idle, .working, .error]
        ]
        for round in 0..<40 {
            status.apply(lanes: lanes(scenarios[round % scenarios.count], sessions: 1 + round % 3, subagents: round % 5), reducesMotion: round % 7 == 0)
            if round % 10 == 0 {
                status.apply(appearance: appearance(intensity: round % 20 == 0 ? 0 : 100, mode: round % 20 == 0 ? .limitar : .todos, limit: 2))
            }
            XCTAssertEqual(status.effectsLayerCount, effectLayers)
            XCTAssertEqual(hologramLayerCount(status), hologramLayers)
        }
        _ = window
    }

    func testEffectsStopWhenAgentsGoIdleOrTheViewLeavesTheWindow() {
        let status = makeStatus()
        let window = attached(status)
        status.apply(lanes: lanes([.working, .working, .waiting, .idle, .idle]), reducesMotion: false)
        XCTAssertGreaterThan(status.effectsAnimationCount, 0)

        status.apply(lanes: lanes([.idle, .idle, .idle, .idle, .idle]), reducesMotion: false)
        XCTAssertTrue(status.effectsLayers.visibleAlertMascots.isEmpty)
        XCTAssertEqual(status.effectsLayers.visibleLinkCount, 0)
        XCTAssertTrue(status.effectsLayers.visibleBadgeMascots.isEmpty)

        status.apply(lanes: lanes([.working, .working, .waiting, .idle, .idle]), reducesMotion: false)
        XCTAssertGreaterThan(status.effectsAnimationCount, 0)
        window.contentView = nil
        XCTAssertEqual(status.effectsAnimationCount, 0)
        XCTAssertFalse(status.effectsLayers.isRunning)
        window.contentView = status
        XCTAssertGreaterThan(status.effectsAnimationCount, 0)
    }

    func testStateTransitionPlaysAShortPulseOnlyWithEffectsOn() throws {
        let status = makeStatus()
        let window = attached(status)
        status.apply(lanes: lanes([.idle, .idle, .idle, .idle, .idle]), reducesMotion: false)
        let ring = try XCTUnwrap(status.effectsLayers.alertLayers(for: .jarvis)?.transitionRing)
        XCTAssertNil(ring.animationKeys())
        status.apply(lanes: lanes([.working, .idle, .idle, .idle, .idle]), reducesMotion: false)
        XCTAssertEqual(ring.animationKeys()?.count, 1)

        status.apply(appearance: appearance(intensity: 0))
        ring.removeAllAnimations()
        status.apply(lanes: lanes([.waiting, .idle, .idle, .idle, .idle]), reducesMotion: false)
        XCTAssertNil(ring.animationKeys())
        _ = window
    }

    func testAccessibilityLabelMentionsConcurrentWork() {
        let status = makeStatus()
        let window = attached(status)
        status.apply(lanes: lanes([.working, .idle, .idle, .idle, .idle], sessions: 2, subagents: 1), reducesMotion: true)
        XCTAssertTrue(status.hologram(for: .jarvis)?.accessibilityLabel()?.contains("3 em andamento") == true)
        _ = window
    }
}

@MainActor
final class BarLivePreviewTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testScenariosDescribeMultiAgentSituations() {
        let order = MascotKind.allCases
        let all = BarPreviewScenario.allActive.lanes(order: order, now: now)
        XCTAssertEqual(all.filter(\.isActive).count, 5)
        let waiting = BarPreviewScenario.waitingMix.lanes(order: order, now: now)
        XCTAssertEqual(waiting.filter { $0.state == .waiting }.count, 1)
        XCTAssertEqual(waiting.filter(\.isActive).count, 3)
        let error = BarPreviewScenario.singleError.lanes(order: order, now: now)
        XCTAssertEqual(error.filter { $0.state == .error }.count, 1)
        XCTAssertEqual(error.filter(\.isActive).count, 1)
        XCTAssertEqual(BarPreviewScenario.allIdle.lanes(order: order, now: now).filter(\.isActive).count, 0)
        XCTAssertEqual(BarPreviewScenario.allIdle.next, .allActive)
    }

    func testPreviewFollowsPreferencesAndCyclesScenarios() throws {
        try GraphicalSession.require()
        let preview = BarLivePreviewView(time: { self.now })
        var preferences = StarkBarPreferences()
        preferences.bar = BarPreferences(mode: .limitar, limit: 2, criterion: .urgencia, pinned: [], idleStyle: .ocultos, effectsIntensityPercent: 60)
        preferences.forcesReducedMotion = true
        preview.apply(preferences)
        preview.show(.allActive)
        XCTAssertEqual(preview.status.visibleMascots.count, 2)
        XCTAssertEqual(preview.status.currentAppearance.effectsIntensity, 0.6, accuracy: 0.0001)

        preview.show(.singleError)
        XCTAssertEqual(preview.status.visibleMascots, [.ultron])
        preview.advance()
        XCTAssertEqual(preview.scenario, .allIdle)
        XCTAssertTrue(preview.status.visibleMascots.isEmpty)

        preferences.setEnabled(.jarvis, false)
        preferences.bar = BarPreferences()
        preview.apply(preferences)
        preview.show(.allActive)
        XCTAssertFalse(preview.status.visibleMascots.contains(.jarvis))
        XCTAssertEqual(preview.status.visibleMascots.count, 4)
    }

    func testLoopRunsOnlyWhileAttachedToAWindow() throws {
        try GraphicalSession.require()
        let preview = BarLivePreviewView()
        XCTAssertFalse(preview.isLooping)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 100), styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = preview
        XCTAssertTrue(preview.isLooping)
        window.contentView = nil
        XCTAssertFalse(preview.isLooping)
    }
}

final class BarSelectionDiagnosticsTests: XCTestCase {
    private func model(_ policy: BarSelectionPolicy, _ lanes: [AgentLane]) -> DiagnosticsViewModel {
        DiagnosticsFactory.model {
            $0.lanes = lanes
            $0.barSelection = LaneSelector.select(lanes: lanes, policy: policy)
        }
    }

    func testSessionsCardExplainsWhoIsOnTheBarAndWhoIsNot() throws {
        var lanes = MascotKind.allCases.map { AgentLane(mascot: $0, state: .working) }
        lanes[4] = AgentLane(mascot: .vision, state: .idle)
        lanes[3] = AgentLane(mascot: .edith, state: .working, isEnabled: false)
        let policy = BarSelectionPolicy(mode: .limitar, limit: 2, criterion: .ordemFixa, pinned: [.vision], idleStyle: .esmaecidos)
        let viewModel = model(policy, lanes)
        let prefix = DiagnosticsViewModel.RowID.barAgentPrefix

        let summary = try XCTUnwrap(viewModel.row(DiagnosticsViewModel.RowID.barSummary))
        XCTAssertTrue(summary.value.hasPrefix("2 de 5"))
        XCTAssertEqual(try XCTUnwrap(viewModel.row(prefix + "vision")).value, Strings.BarSelection.shownPinned)
        XCTAssertEqual(try XCTUnwrap(viewModel.row(prefix + "jarvis")).value, Strings.BarSelection.shownPriority(rank: 1))
        XCTAssertEqual(try XCTUnwrap(viewModel.row(prefix + "ultron")).value, Strings.BarSelection.hiddenOverLimit(2))
        XCTAssertEqual(try XCTUnwrap(viewModel.row(prefix + "edith")).value, Strings.BarSelection.hiddenDisabled)
    }

    func testCardStaysUntouchedWithoutASelection() {
        let viewModel = DiagnosticsFactory.model()
        XCTAssertNil(viewModel.row(DiagnosticsViewModel.RowID.barSummary))
    }

    func testAllModeSummaryMentionsCompressedSlots() throws {
        let lanes = MascotKind.allCases.map { AgentLane(mascot: $0, state: .idle) }
        let viewModel = model(BarSelectionPolicy(), lanes)
        let summary = try XCTUnwrap(viewModel.row(DiagnosticsViewModel.RowID.barSummary))
        XCTAssertTrue(summary.value.contains(Strings.BarSelection.compressedSlots))
        XCTAssertTrue(summary.value.contains(Strings.BarSelection.modeAll))
    }
}
