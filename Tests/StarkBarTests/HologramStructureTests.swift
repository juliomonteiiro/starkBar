import AppKit
import QuartzCore
import XCTest
@testable import StarkBarCore

@MainActor
private final class FakeMotion: MotionPreferenceProviding {
    var reducesMotion: Bool

    init(_ reducesMotion: Bool = false) {
        self.reducesMotion = reducesMotion
    }
}

@MainActor
private final class Visibility {
    var isVisible = true
}

@MainActor
private struct Harness {
    let view: HologramView
    let window: NSWindow
    let motion: FakeMotion
    let visibility: Visibility
    let windowNotifications: NotificationCenter
    let workspaceNotifications: NotificationCenter

    init(_ mascot: MascotKind, reducesMotion: Bool = false) {
        let motion = FakeMotion(reducesMotion)
        let visibility = Visibility()
        let windowNotifications = NotificationCenter()
        let workspaceNotifications = NotificationCenter()
        let environment = HologramEnvironment(
            motion: motion,
            windowNotifications: windowNotifications,
            workspaceNotifications: workspaceNotifications,
            isWindowVisible: { _ in visibility.isVisible }
        )
        let frame = NSRect(x: 0, y: 0, width: 36, height: 30)
        view = mascot.makeHologramView(environment: environment)
        window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: true)
        view.frame = frame
        window.contentView = view
        self.motion = motion
        self.visibility = visibility
        self.windowNotifications = windowNotifications
        self.workspaceNotifications = workspaceNotifications
    }

    func present(_ state: AssistantState, subagents: Int = 0) {
        view.apply(state: state)
        view.apply(subagentCount: subagents)
        view.setPresented(true, animated: false)
    }
}

private let everyState: [AssistantState] = [.idle, .thinking, .working, .waiting, .completed, .error, .inactive]

@MainActor
final class HologramLifecycleTests: XCTestCase {
    override func setUpWithError() throws {
        try GraphicalSession.require()
    }

    func testRemovingTheViewFromItsWindowLeavesNoAnimationOnAnyLayer() {
        for mascot in MascotKind.allCases {
            let harness = Harness(mascot)
            harness.present(.working, subagents: 3)
            harness.view.glitch()
            harness.view.ping()
            harness.view.apply(state: .working, urgency: .calm)
            XCTAssertFalse(harness.view.animationKeysByLayer.isEmpty, "\(mascot)")

            harness.window.contentView = NSView()
            XCTAssertTrue(harness.view.animationKeysByLayer.isEmpty, "\(mascot)")
            XCTAssertFalse(harness.view.isAnimating)
            XCTAssertFalse(harness.view.isGlitching)
        }
    }

    func testHidingTheViewLeavesNoAnimationOnAnyLayer() {
        for mascot in MascotKind.allCases {
            let harness = Harness(mascot)
            harness.present(.thinking, subagents: 2)
            harness.view.glitch()
            harness.view.setPresented(false, animated: false)
            XCTAssertTrue(harness.view.animationKeysByLayer.isEmpty, "\(mascot)")
        }
    }

    func testCompletedFadeOutLeavesNoAnimationOnAnyLayer() {
        let harness = Harness(.ultron)
        harness.present(.working, subagents: 2)
        harness.view.setPresented(false, animated: true)
        XCTAssertTrue(harness.view.isAnimating)

        harness.view.completeFadeOut()
        XCTAssertTrue(harness.view.isHidden)
        let remaining = harness.view.animationKeysByLayer.flatMap(\.keys).filter { $0 != AnimationKey.presence.rawValue }
        XCTAssertTrue(remaining.isEmpty, "\(remaining)")
    }

    func testAStaleFadeOutCompletionDoesNotHideAViewPresentedAgain() {
        let harness = Harness(.jarvis)
        harness.present(.working)
        harness.view.setPresented(false, animated: true)
        harness.view.setPresented(true, animated: false)

        harness.view.completeFadeOut()
        XCTAssertFalse(harness.view.isHidden)
        XCTAssertTrue(harness.view.isPresented)
        XCTAssertTrue(harness.view.isAnimating)
    }

    func testSuspendedWindowStopsAnimationsAndResumesWhenVisibleAgain() {
        let harness = Harness(.ultron)
        harness.present(.working, subagents: 2)
        XCTAssertTrue(harness.view.isAnimating)

        harness.visibility.isVisible = false
        harness.windowNotifications.post(name: NSWindow.didChangeOcclusionStateNotification, object: harness.window)
        XCTAssertFalse(harness.view.isAnimating)
        XCTAssertTrue(harness.view.animationKeysByLayer.isEmpty)

        harness.visibility.isVisible = true
        harness.windowNotifications.post(name: NSWindow.didChangeOcclusionStateNotification, object: harness.window)
        XCTAssertTrue(harness.view.isAnimating)
        XCTAssertEqual(harness.view.orbitingSatelliteCount, 2)
    }

    func testScreenAndSystemSleepPauseAndResumeAnimations() {
        let harness = Harness(.jarvis)
        harness.present(.thinking)

        harness.workspaceNotifications.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        XCTAssertFalse(harness.view.isAnimating)
        harness.workspaceNotifications.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
        XCTAssertTrue(harness.view.isAnimating)

        harness.workspaceNotifications.post(name: NSWorkspace.willSleepNotification, object: nil)
        XCTAssertFalse(harness.view.isAnimating)
        harness.workspaceNotifications.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
        XCTAssertFalse(harness.view.isAnimating)
        harness.workspaceNotifications.post(name: NSWorkspace.didWakeNotification, object: nil)
        XCTAssertTrue(harness.view.isAnimating)
    }

    func testGlitchIsIgnoredWhileSuspended() {
        let harness = Harness(.jarvis)
        harness.present(.working)
        harness.workspaceNotifications.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        harness.view.glitch()
        XCTAssertFalse(harness.view.isGlitching)
    }

    func testInjectedMotionPreferenceIsReadWhenNoValueIsGiven() {
        let harness = Harness(.jarvis, reducesMotion: true)
        XCTAssertTrue(harness.view.reducesMotion)
        harness.present(.working, subagents: 2)
        XCTAssertTrue(harness.view.infiniteAnimationKeys.isEmpty)
        XCTAssertEqual(harness.view.orbitingSatelliteCount, 0)

        harness.motion.reducesMotion = false
        harness.view.refreshMotion()
        XCTAssertFalse(harness.view.reducesMotion)
        XCTAssertFalse(harness.view.infiniteAnimationKeys.isEmpty)
        XCTAssertEqual(harness.view.orbitingSatelliteCount, 2)
    }
}

@MainActor
final class HologramApplyTests: XCTestCase {
    override func setUpWithError() throws {
        try GraphicalSession.require()
    }

    func testApplyingTheSameConfigurationAgainKeepsTheRunningAnimations() throws {
        for mascot in MascotKind.allCases {
            let harness = Harness(mascot)
            harness.present(.working, subagents: 2)
            let part = try XCTUnwrap(harness.view.spinners.first { $0.spin != nil })
            let spin = try XCTUnwrap(part.layer.animation(forKey: AnimationKey.spin.rawValue))
            let keysBefore = harness.view.animationKeysByLayer.map { $0.keys.sorted() }

            harness.view.apply(state: .working)
            harness.view.apply(state: .working, urgency: .urgent)
            harness.view.refreshMotion()
            harness.view.apply(subagentCount: 2)

            XCTAssertTrue(part.layer.animation(forKey: AnimationKey.spin.rawValue) === spin, "\(mascot)")
            XCTAssertEqual(harness.view.animationKeysByLayer.map { $0.keys.sorted() }, keysBefore, "\(mascot)")
        }
    }

    func testChangingTheStateReplacesTheAnimations() throws {
        let harness = Harness(.jarvis)
        harness.present(.working)
        let part = try XCTUnwrap(harness.view.spinners.first { $0.spin != nil })
        let spin = try XCTUnwrap(part.layer.animation(forKey: AnimationKey.spin.rawValue))

        harness.view.apply(state: .thinking)
        let next = try XCTUnwrap(part.layer.animation(forKey: AnimationKey.spin.rawValue))
        XCTAssertFalse(next === spin)
    }

    func testApplyDoesNotRelayoutWhenTheBoundsDidNotChange() {
        let stack = HologramLayerStack(rig: MascotRigs.jarvis)
        XCTAssertTrue(stack.layout(in: CGRect(x: 0, y: 0, width: 36, height: 30)))
        XCTAssertFalse(stack.layout(in: CGRect(x: 0, y: 0, width: 36, height: 30)))
        XCTAssertTrue(stack.layout(in: CGRect(x: 0, y: 0, width: 60, height: 60)))
    }

    func testInfiniteAnimationCountsPerState() {
        let expected: [MascotKind: [AssistantState: Int]] = [
            .jarvis: [.idle: 10, .thinking: 11, .working: 11, .waiting: 5, .completed: 8, .error: 8, .inactive: 10],
            .ultron: [.idle: 7, .thinking: 14, .working: 14, .waiting: 5, .completed: 5, .error: 8, .inactive: 7],
            .friday: [.idle: 8, .thinking: 9, .working: 9, .waiting: 5, .completed: 6, .error: 6, .inactive: 8],
            .edith: [.idle: 11, .thinking: 12, .working: 12, .waiting: 5, .completed: 9, .error: 10, .inactive: 11],
            .vision: [.idle: 9, .thinking: 10, .working: 10, .waiting: 5, .completed: 7, .error: 8, .inactive: 9]
        ]
        for mascot in MascotKind.allCases {
            for state in everyState {
                let harness = Harness(mascot)
                harness.present(state)
                XCTAssertEqual(harness.view.infiniteAnimationKeys.count, expected[mascot]?[state], "\(mascot) \(state)")
            }
        }
    }

    func testOnlyThinkingAndWorkingMorphTheGeometry() {
        for state in everyState {
            let harness = Harness(.ultron)
            harness.present(state)
            let morphs = harness.view.infiniteAnimationKeys.filter { $0 == AnimationKey.morph.rawValue }.count
            XCTAssertEqual(morphs > 0, state == .thinking || state == .working, "\(state)")
        }
    }

    func testReducedMotionLeavesNoInfiniteAnimationForAnyStateOrUrgency() {
        for mascot in MascotKind.allCases {
            for state in everyState {
                for urgency in [WaitUrgency.calm, .attention, .urgent] {
                    let harness = Harness(mascot, reducesMotion: true)
                    harness.view.apply(state: state, urgency: urgency)
                    harness.view.apply(subagentCount: 3)
                    harness.view.setPresented(true, animated: false)
                    harness.view.glitch()
                    harness.view.ping()
                    XCTAssertTrue(harness.view.infiniteAnimationKeys.isEmpty, "\(mascot) \(state) \(urgency)")
                    XCTAssertFalse(harness.view.isOrbiting, "\(mascot) \(state) \(urgency)")
                }
            }
        }
    }

    func testRepeatedGlitchesWithReducedMotionAddNothingToTheLayers() {
        let harness = Harness(.ultron, reducesMotion: true)
        harness.present(.working)
        for _ in 0..<3 {
            harness.view.glitch()
        }
        XCTAssertTrue(harness.view.animationKeysByLayer.allSatisfy { entry in
            !entry.keys.contains { $0.hasPrefix("glitch-") && $0 != AnimationKey.glitchFlash.rawValue }
        })
    }
}

final class MascotProfileCoherenceTests: XCTestCase {
    func testReducedProfileIsTheStaticVariantOfTheAnimatedOne() {
        for state in everyState {
            for urgency in [WaitUrgency.calm, .attention, .urgent] {
                let animated = MascotAnimationProfile.profile(for: state, urgency: urgency, reduceMotion: false)
                let reduced = MascotAnimationProfile.profile(for: state, urgency: urgency, reduceMotion: true)
                XCTAssertEqual(reduced, animated.staticVariant, "\(state) \(urgency)")
                XCTAssertEqual(reduced.glowOpacity, animated.glowOpacity)
                XCTAssertEqual(reduced.nucleusOpacity, animated.nucleusOpacity)
                XCTAssertNil(reduced.rotation)
                XCTAssertNil(reduced.pulseDuration)
                XCTAssertNil(reduced.rippleDuration)
                XCTAssertFalse(reduced.animatesGeometry)
                XCTAssertFalse(reduced.morphsGeometry)
                XCTAssertFalse(reduced.playsCompletionBurst)
            }
        }
    }

    func testOnlyThinkingAndWorkingMorph() {
        for state in everyState {
            let profile = MascotAnimationProfile.preset(for: state)
            XCTAssertEqual(profile.morphsGeometry, state == .thinking || state == .working, "\(state)")
            if profile.morphsGeometry {
                XCTAssertTrue(profile.animatesGeometry)
            }
        }
    }

    func testUrgencyOnlyChangesTheWaitingProfile() {
        for state in everyState where state != .waiting {
            let calm = MascotAnimationProfile.profile(for: state, urgency: .calm, reduceMotion: false)
            XCTAssertEqual(MascotAnimationProfile.profile(for: state, urgency: .urgent, reduceMotion: false), calm, "\(state)")
        }
        let calm = MascotAnimationProfile.profile(for: .waiting, urgency: .calm, reduceMotion: false)
        let urgent = MascotAnimationProfile.profile(for: .waiting, urgency: .urgent, reduceMotion: false)
        XCTAssertLessThan(urgent.pulseDuration ?? .infinity, calm.pulseDuration ?? 0)
    }
}

@MainActor
final class MascotGeometryStructureTests: XCTestCase {
    private func elementKinds(of path: CGPath) -> [CGPathElementType.RawValue] {
        var kinds: [CGPathElementType.RawValue] = []
        path.applyWithBlock { element in
            kinds.append(element.pointee.type.rawValue)
        }
        return kinds
    }

    func testMorphTargetsKeepTheStructureOfTheirOriginalOutline() {
        var morphs = 0
        for mascot in MascotKind.allCases {
            for spec in MascotRigs.rig(for: mascot).layers {
                guard case .morph(let target, _) = spec.decoration else {
                    continue
                }
                morphs += 1
                XCTAssertEqual(elementKinds(of: spec.path), elementKinds(of: target), "\(mascot) \(spec.name)")
                let glowTarget = spec.glowMorphTarget
                XCTAssertNotNil(glowTarget, "\(mascot) \(spec.name)")
                if let glowTarget {
                    XCTAssertEqual(elementKinds(of: spec.glowPath), elementKinds(of: glowTarget), "\(mascot) \(spec.name)")
                }
            }
        }
        XCTAssertGreaterThan(morphs, 0)
    }

    func testOnlyUltronDeclaresMorphs() {
        let hasMorph: (MascotKind) -> Bool = { mascot in
            MascotRigs.rig(for: mascot).layers.contains { spec in
                if case .morph = spec.decoration {
                    return true
                }
                return false
            }
        }
        XCTAssertFalse(hasMorph(.jarvis))
        XCTAssertTrue(hasMorph(.ultron))
    }
}

@MainActor
final class StatusViewStructureTests: XCTestCase {
    override func setUpWithError() throws {
        try GraphicalSession.require()
    }

    private func attached(_ status: TouchBarStatusView) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: TouchBarStatusView.preferredSize), styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = status
        status.frame = NSRect(origin: .zero, size: TouchBarStatusView.preferredSize)
        return window
    }

    func testAllInactiveCoversEveryMascotOnce() {
        let lanes = AgentLane.allInactive
        XCTAssertEqual(lanes.map(\.mascot), MascotKind.allCases)
        XCTAssertTrue(lanes.allSatisfy { $0.state == .inactive && !$0.isVisible })
    }

    func testFirstPlacementDoesNotDependOnAZeroFrame() {
        let status = TouchBarStatusView()
        status.apply(appearance: .hidingIdleAgents, reducesMotion: true)
        let window = attached(status)
        status.apply(
            lanes: [AgentLane(mascot: .jarvis, state: .working), AgentLane(mascot: .ultron, state: .thinking)],
            reducesMotion: true
        )
        let jarvis = status.hologram(for: .jarvis)?.frame
        let ultron = status.hologram(for: .ultron)?.frame
        XCTAssertEqual(jarvis?.size, NSSize(width: 30, height: 30))
        XCTAssertEqual(ultron?.size, NSSize(width: 30, height: 30))
        XCTAssertEqual(ultron.map { $0.minX - (jarvis?.maxX ?? 0) }, 4)
        _ = window
    }

    func testLayoutLeavesHologramsAloneWhenNothingMoved() {
        let status = TouchBarStatusView()
        status.apply(appearance: .hidingIdleAgents, reducesMotion: true)
        let window = attached(status)
        status.apply(lanes: [AgentLane(mascot: .jarvis, state: .working)], reducesMotion: true)
        let hologram = status.hologram(for: .jarvis)
        let placed = hologram?.frame
        hologram?.frame.origin.x += 5
        status.layout()
        XCTAssertEqual(hologram?.frame.minX, (placed?.minX ?? 0) + 5)
        _ = window
    }

    func testLayoutCorrectsHologramsWhenTheBarChangesHeight() {
        let status = TouchBarStatusView()
        status.apply(appearance: .hidingIdleAgents, reducesMotion: true)
        let window = attached(status)
        status.apply(lanes: [AgentLane(mascot: .jarvis, state: .working)], reducesMotion: true)
        status.setFrameSize(NSSize(width: status.frame.width, height: 40))
        status.layout()
        XCTAssertEqual(status.hologram(for: .jarvis)?.frame.minY, 5)
        _ = window
    }
}
