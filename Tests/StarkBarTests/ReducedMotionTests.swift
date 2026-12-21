import AppKit
import QuartzCore
import XCTest
@testable import StarkBarCore

@MainActor
final class ReducedMotionTests: XCTestCase {
    override func setUpWithError() throws {
        try GraphicalSession.require()
    }

    private let frame = NSRect(x: 0, y: 0, width: 36, height: 30)

    override func tearDown() {
        MainActor.assumeIsolated {
            MotionPolicy.forcesReducedMotion = false
        }
        super.tearDown()
    }

    private func presentedView(_ mascot: MascotKind, state: AssistantState, reducesMotion: Bool, subagents: Int = 0) -> (HologramView, NSWindow) {
        let view = mascot.makeHologramView()
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: true)
        view.frame = frame
        window.contentView = view
        view.apply(state: state, reducesMotion: reducesMotion)
        view.apply(subagentCount: subagents)
        view.setPresented(true, animated: false)
        return (view, window)
    }

    func testPresenceAnimationIsOnlyAnOpacityFadeWithReducedMotion() {
        for presenting in [true, false] {
            let reduced = HologramAnimations.presenceAnimation(presenting: presenting, reducesMotion: true)
            let reducedKeyPaths = (reduced.animations ?? []).compactMap { ($0 as? CABasicAnimation)?.keyPath }
            XCTAssertEqual(reducedKeyPaths, ["opacity"])

            let full = HologramAnimations.presenceAnimation(presenting: presenting, reducesMotion: false)
            let fullKeyPaths = (full.animations ?? []).compactMap { ($0 as? CABasicAnimation)?.keyPath }
            XCTAssertEqual(Set(fullKeyPaths), ["opacity", "transform.scale"])
        }
    }

    func testMarkRevealBecomesAnOpacityFadeWithReducedMotion() {
        XCTAssertEqual(HologramAnimations.markReveal(delay: 0.5, reducesMotion: false).keyPath, "strokeEnd")
        let reduced = HologramAnimations.markReveal(delay: 0.5, reducesMotion: true)
        XCTAssertEqual(reduced.keyPath, "opacity")
        XCTAssertEqual(reduced.beginTime, 0)
        XCTAssertLessThanOrEqual(reduced.duration, 0.3)
        XCTAssertEqual(reduced.repeatCount, 0)
    }

    func testGlitchFlashIsASingleShortFadeWithReducedMotion() throws {
        let reduced = GlitchEffect.flash(reducesMotion: true)
        let values = try XCTUnwrap((reduced.values as? [NSNumber])?.map(\.floatValue))
        XCTAssertEqual(values.count, 3)
        XCTAssertEqual(values.first, 0)
        XCTAssertEqual(values.last, 0)
        XCTAssertEqual(values.filter { $0 > 0 }.count, 1)
        XCTAssertLessThanOrEqual(reduced.duration, 0.3)
        XCTAssertLessThan(try XCTUnwrap(values.max()), GlitchEffect.peakOpacity)
        XCTAssertEqual(reduced.repeatCount, 0)

        XCTAssertGreaterThan(GlitchEffect.flash(reducesMotion: false).values?.count ?? 0, 3)
    }

    func testGlitchWithReducedMotionAddsNoTremorShakeOrCoreFlash() {
        let stack = HologramLayerStack(rig: MascotRigs.jarvis)
        let targets = stack.glitchTargets
        let effect = stack.glitch
        effect.play(on: targets, reducesMotion: true)
        XCTAssertTrue(effect.isPlaying)
        XCTAssertNil(targets.content.animationKeys())
        XCTAssertTrue(targets.shaking.allSatisfy { $0.animationKeys() == nil })
        XCTAssertNil(targets.core.animationKeys())

        effect.cancel(on: targets)
        XCTAssertFalse(effect.isPlaying)

        effect.play(on: targets, reducesMotion: false)
        XCTAssertEqual(targets.content.animationKeys()?.count, 1)
        XCTAssertTrue(targets.shaking.allSatisfy { $0.animationKeys()?.count == 1 })
        XCTAssertEqual(targets.core.animationKeys()?.count, 1)

        effect.cancel(on: targets)
        XCTAssertNil(targets.content.animationKeys())
        XCTAssertTrue(targets.shaking.allSatisfy { $0.animationKeys() == nil })
        XCTAssertNil(targets.core.animationKeys())
    }

    func testReducedMotionLeavesNoDecorativeAnimationOnTheGeometry() {
        for mascot in MascotKind.allCases {
            let (calm, calmWindow) = presentedView(mascot, state: .working, reducesMotion: true)
            XCTAssertTrue(calm.spinners.allSatisfy { ($0.layer.animationKeys() ?? []).isEmpty }, "\(mascot)")
            XCTAssertTrue(calm.geometryLayers.allSatisfy { ($0.animationKeys() ?? []).isEmpty }, "\(mascot)")

            let (moving, movingWindow) = presentedView(mascot, state: .working, reducesMotion: false)
            XCTAssertTrue(moving.spinners.contains { !($0.layer.animationKeys() ?? []).isEmpty }, "\(mascot)")
            _ = (calmWindow, movingWindow)
        }
    }

    func testReducedMotionKeepsSatellitesStillAndAtTheirFinalScale() {
        let (view, window) = presentedView(.jarvis, state: .working, reducesMotion: true, subagents: 2)
        XCTAssertEqual(view.visibleSatelliteCount, 2)
        XCTAssertEqual(view.orbitingSatelliteCount, 0)
        XCTAssertEqual(view.satelliteDotScales, [1, 1, 1, 1])
        _ = window

        let (moving, movingWindow) = presentedView(.jarvis, state: .working, reducesMotion: false, subagents: 2)
        XCTAssertEqual(moving.satelliteDotScales[0], 1)
        XCTAssertLessThan(moving.satelliteDotScales[3], 1)
        _ = movingWindow
    }

    func testSatelliteEmphasisStaysAStaticShapeCueWithReducedMotion() {
        let field = SatelliteField(mascot: .ultron)
        field.apply(count: 6, animated: false, reducesMotion: true)
        XCTAssertEqual(field.dotScales.last ?? 0, 1.55, accuracy: 0.001)
        field.apply(count: 0, animated: false, reducesMotion: true)
        XCTAssertEqual(field.dotScales, [1, 1, 1, 1])
    }

    func testRefreshMotionFlipsRunningHologramsBetweenCalmAndMoving() {
        let (view, window) = presentedView(.ultron, state: .working, reducesMotion: false, subagents: 3)
        XCTAssertEqual(view.orbitingSatelliteCount, 3)

        view.refreshMotion(reducesMotion: true)
        XCTAssertTrue(view.reducesMotion)
        XCTAssertEqual(view.orbitingSatelliteCount, 0)
        XCTAssertTrue(view.spinners.allSatisfy { ($0.layer.animationKeys() ?? []).isEmpty })
        XCTAssertEqual(view.satelliteDotScales, [1, 1, 1, 1])
        XCTAssertEqual(view.visibleSatelliteCount, 3)

        view.refreshMotion(reducesMotion: false)
        XCTAssertFalse(view.reducesMotion)
        XCTAssertEqual(view.orbitingSatelliteCount, 3)
        _ = window
    }

    func testTheValueIsReadOncePerApplyAndSharedByEveryHologram() {
        let status = TouchBarStatusView()
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = status
        status.apply(
            lanes: [AgentLane(mascot: .jarvis, state: .working, subagentCount: 2), AgentLane(mascot: .ultron, state: .thinking)]
                + MascotKind.introducedInSchemaVersion4.map { AgentLane(mascot: $0, state: .inactive) },
            reducesMotion: true
        )
        for mascot in MascotKind.allCases {
            XCTAssertEqual(status.hologram(for: mascot)?.reducesMotion, true)
        }
        XCTAssertEqual(status.hologram(for: .jarvis)?.orbitingSatelliteCount, 0)
    }

    func testSlideIsDisabledWithReducedMotion() {
        XCTAssertTrue(TouchBarStatusView.shouldSlide(animated: true, reducesMotion: false, hasWindow: true))
        XCTAssertFalse(TouchBarStatusView.shouldSlide(animated: true, reducesMotion: true, hasWindow: true))
        XCTAssertFalse(TouchBarStatusView.shouldSlide(animated: false, reducesMotion: false, hasWindow: true))
        XCTAssertFalse(TouchBarStatusView.shouldSlide(animated: true, reducesMotion: false, hasWindow: false))
    }

    func testSystemAccessibilityNotificationRefreshesMotionLive() {
        let center = NotificationCenter()
        let controller = TouchBarController(accessibilityNotificationCenter: center)
        let item = controller.touchBar(controller.touchBar, makeItemForIdentifier: TouchBarController.statusItemIdentifier)
        let status = item?.view as? TouchBarStatusView
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = status
        controller.update(lanes: [AgentLane(mascot: .jarvis, state: .working, subagentCount: 2), AgentLane(mascot: .ultron, state: .inactive)])
        let jarvis = status?.hologram(for: .jarvis)
        XCTAssertEqual(jarvis?.orbitingSatelliteCount, 2)
        XCTAssertEqual(jarvis?.reducesMotion, false)

        MotionPolicy.forcesReducedMotion = true
        center.post(name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        XCTAssertEqual(jarvis?.reducesMotion, true)
        XCTAssertEqual(jarvis?.orbitingSatelliteCount, 0)

        MotionPolicy.forcesReducedMotion = false
        center.post(name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        XCTAssertEqual(jarvis?.orbitingSatelliteCount, 2)
    }
}

@MainActor
final class AnimationLifecycleTests: XCTestCase {
    override func setUpWithError() throws {
        try GraphicalSession.require()
    }

    private let frame = NSRect(x: 0, y: 0, width: 36, height: 30)

    private func attach(_ view: NSView) -> NSWindow {
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: true)
        view.frame = frame
        window.contentView = view
        return window
    }

    func testHologramThatIsNotPresentedRunsNoAnimations() {
        let view = MascotKind.jarvis.makeHologramView()
        let window = attach(view)
        view.apply(state: .working, reducesMotion: false)
        view.apply(subagentCount: 3)
        XCTAssertFalse(view.isAnimating)
        XCTAssertEqual(view.orbitingSatelliteCount, 0)
        XCTAssertTrue(view.spinners.allSatisfy { ($0.layer.animationKeys() ?? []).isEmpty })
        _ = window
    }

    func testPresentingStartsAndHidingStopsEveryAnimation() {
        let view = MascotKind.ultron.makeHologramView()
        let window = attach(view)
        view.apply(state: .working, reducesMotion: false)
        view.apply(subagentCount: 2)

        view.setPresented(true, animated: false)
        XCTAssertTrue(view.isAnimating)
        XCTAssertEqual(view.orbitingSatelliteCount, 2)
        XCTAssertTrue(view.spinners.contains { !($0.layer.animationKeys() ?? []).isEmpty })

        view.setPresented(false, animated: false)
        XCTAssertFalse(view.isAnimating)
        XCTAssertEqual(view.orbitingSatelliteCount, 0)
        XCTAssertTrue(view.geometryLayers.allSatisfy { ($0.animationKeys() ?? []).isEmpty })
        _ = window
    }

    func testStateChangesWhileHiddenDoNotRestartAnimations() {
        let view = MascotKind.jarvis.makeHologramView()
        let window = attach(view)
        view.apply(state: .inactive, reducesMotion: false)
        view.apply(state: .working, reducesMotion: false)
        view.apply(state: .waiting, urgency: .urgent, reducesMotion: false)
        XCTAssertFalse(view.isAnimating)
        view.setPresented(true, animated: false)
        XCTAssertTrue(view.isAnimating)
        _ = window
    }

    func testFadeOutKeepsAnimatingUntilTheTransitionEnds() {
        let view = MascotKind.jarvis.makeHologramView()
        let window = attach(view)
        view.apply(state: .completed, reducesMotion: false)
        view.setPresented(true, animated: false)
        view.setPresented(false, animated: true)
        XCTAssertTrue(view.isAnimating)
        _ = window
    }

    func testSatellitesDoNotOrbitWithoutSubagents() {
        let view = MascotKind.jarvis.makeHologramView()
        let window = attach(view)
        view.apply(state: .working, reducesMotion: false)
        view.setPresented(true, animated: false)
        view.apply(subagentCount: 0)
        XCTAssertFalse(view.isOrbiting)

        view.apply(subagentCount: 2)
        XCTAssertEqual(view.orbitingSatelliteCount, 2)
        view.apply(subagentCount: 6)
        XCTAssertEqual(view.orbitingSatelliteCount, SatelliteField.maximumVisible)
        view.apply(subagentCount: 0)
        XCTAssertEqual(view.orbitingSatelliteCount, 0)
        _ = window
    }

    func testSatelliteFieldOrbitsOnlyVisibleSlots() {
        let field = SatelliteField(mascot: .jarvis)
        field.updateOrbit(active: true)
        XCTAssertEqual(field.orbitingCount, 0)
        field.apply(count: 1, animated: false)
        XCTAssertEqual(field.orbitingCount, 1)
        field.apply(count: 3, animated: false)
        XCTAssertEqual(field.orbitingCount, 3)
        field.updateOrbit(active: false)
        XCTAssertEqual(field.orbitingCount, 0)
    }

    func testStatusViewNeverAnimatesLanesThatAreIdleOrInactive() {
        let status = TouchBarStatusView()
        status.apply(appearance: .hidingIdleAgents, reducesMotion: false)
        let window = attach(status)
        status.apply(lanes: [AgentLane(mascot: .jarvis, state: .idle), AgentLane(mascot: .ultron, state: .inactive)], reducesMotion: false)
        for mascot in MascotKind.allCases {
            XCTAssertEqual(status.hologram(for: mascot)?.isAnimating, false, "\(mascot)")
            XCTAssertEqual(status.hologram(for: mascot)?.orbitingSatelliteCount, 0, "\(mascot)")
        }
        _ = window
    }

    func testStatusViewStopsAnimationsWhenALaneGoesIdleAfterItsFadeOut() {
        let status = TouchBarStatusView()
        status.apply(appearance: .hidingIdleAgents, reducesMotion: false)
        let window = attach(status)
        status.apply(lanes: [AgentLane(mascot: .jarvis, state: .working, subagentCount: 2), AgentLane(mascot: .ultron, state: .thinking)], reducesMotion: false)
        XCTAssertEqual(status.hologram(for: .jarvis)?.isAnimating, true)
        XCTAssertEqual(status.hologram(for: .ultron)?.isAnimating, true)

        status.apply(lanes: [AgentLane(mascot: .jarvis, state: .idle), AgentLane(mascot: .ultron, state: .inactive)], reducesMotion: false)
        XCTAssertEqual(status.hologram(for: .jarvis)?.isAnimating, true)
        for mascot in MascotKind.allCases {
            status.hologram(for: mascot)?.completeFadeOut()
            XCTAssertEqual(status.hologram(for: mascot)?.isAnimating, false, "\(mascot)")
            XCTAssertEqual(status.hologram(for: mascot)?.orbitingSatelliteCount, 0, "\(mascot)")
        }
        _ = window
    }

    func testStatusViewsAreHeldWeaklyByTheController() {
        let controller = TouchBarController(accessibilityNotificationCenter: NotificationCenter())
        XCTAssertTrue(controller.statusViews.isEmpty)
        for _ in 0..<5 {
            autoreleasepool {
                _ = controller.touchBar(controller.touchBar, makeItemForIdentifier: TouchBarController.statusItemIdentifier)
            }
        }
        XCTAssertTrue(controller.statusViews.isEmpty)

        let kept = controller.touchBar(controller.touchBar, makeItemForIdentifier: TouchBarController.statusItemIdentifier)
        XCTAssertEqual(controller.statusViews.count, 1)
        XCTAssertTrue(controller.statusViews.first === kept?.view)
    }
}
