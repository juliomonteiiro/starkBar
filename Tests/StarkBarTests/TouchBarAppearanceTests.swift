import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class TouchBarAppearanceTests: XCTestCase {
    override func setUpWithError() throws {
        try GraphicalSession.require()
    }

    private func attached(_ status: TouchBarStatusView) -> NSWindow {
        let size = TouchBarStatusView.preferredSize
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = status
        status.frame = NSRect(origin: .zero, size: size)
        return window
    }

    private func appearance(_ configure: (inout StarkBarPreferences) -> Void) -> TouchBarAppearance {
        var preferences = StarkBarPreferences()
        preferences.bar.idleStyle = .ocultos
        configure(&preferences)
        return TouchBarAppearance(preferences: preferences)
    }

    private func makeStatus() -> TouchBarStatusView {
        let status = TouchBarStatusView()
        status.apply(appearance: appearance { _ in }, reducesMotion: true)
        return status
    }

    private let both = [AgentLane(mascot: .jarvis, state: .working), AgentLane(mascot: .ultron, state: .thinking)]

    func testDefaultAppearanceKeepsTheOriginalGeometry() throws {
        let status = makeStatus()
        let window = attached(status)
        status.apply(lanes: both, reducesMotion: true)
        XCTAssertEqual(status.hologram(for: .jarvis)?.frame, NSRect(x: 2, y: 0, width: 30, height: 30))
        XCTAssertEqual(status.hologram(for: .ultron)?.frame, NSRect(x: 36, y: 0, width: 30, height: 30))
        XCTAssertEqual(TouchBarStatusView.preferredSize(forVisibleLanes: 2), NSSize(width: 68, height: 30))
        XCTAssertEqual(status.intrinsicContentSize, NSSize(width: 68, height: 30))
        _ = window
    }

    func testScaleShrinksTheHologramCenteredInItsSlotWithoutMovingTheLayout() throws {
        let status = makeStatus()
        let window = attached(status)
        status.apply(lanes: both, reducesMotion: true)
        status.apply(appearance: appearance { $0.appearance.hologramScale = 0.8 }, reducesMotion: true)

        XCTAssertEqual(status.hologram(for: .jarvis)?.frame, NSRect(x: 5, y: 3, width: 24, height: 24))
        XCTAssertEqual(status.hologram(for: .ultron)?.frame, NSRect(x: 39, y: 3, width: 24, height: 24))
        XCTAssertEqual(status.intrinsicContentSize, NSSize(width: 68, height: 30), "a largura do item não muda")

        status.apply(appearance: appearance { _ in }, reducesMotion: true)
        XCTAssertEqual(status.hologram(for: .jarvis)?.frame, NSRect(x: 2, y: 0, width: 30, height: 30))
        _ = window
    }

    func testScaleKeepsHologramsCenteredWhenTheBarIsTaller() {
        let status = makeStatus()
        let window = attached(status)
        status.apply(lanes: [AgentLane(mascot: .jarvis, state: .working)], reducesMotion: true)
        status.apply(appearance: appearance { $0.appearance.hologramScale = 0.8 }, reducesMotion: true)
        status.setFrameSize(NSSize(width: status.frame.width, height: 40))
        status.layout()
        XCTAssertEqual(status.hologram(for: .jarvis)?.frame.midY, 20)
        _ = window
    }

    func testOrderPlacesTheHologramsInTheChosenSequence() {
        let status = makeStatus()
        let window = attached(status)
        status.apply(lanes: both, reducesMotion: true)
        XCTAssertEqual(status.presentedMascots, [.jarvis, .ultron])

        status.apply(appearance: appearance { $0.appearance.agentOrder = [.ultron, .jarvis] }, reducesMotion: true)
        XCTAssertEqual(status.presentedMascots, [.ultron, .jarvis])
        XCTAssertEqual(status.hologram(for: .ultron)?.frame.minX, 2)
        XCTAssertEqual(status.hologram(for: .jarvis)?.frame.minX, 36)
        _ = window
    }

    func testOnlyTheLonePresentedAgentTakesTheFirstSlotWhateverTheOrder() {
        let status = makeStatus()
        let window = attached(status)
        status.apply(appearance: appearance { $0.appearance.agentOrder = [.ultron, .jarvis] }, reducesMotion: true)
        status.apply(lanes: [AgentLane(mascot: .jarvis, state: .working)], reducesMotion: true)
        XCTAssertEqual(status.hologram(for: .jarvis)?.frame.minX, 2)
        _ = window
    }

    func testStyleReachesEachHologramByAgent() {
        let status = makeStatus()
        let accent = AccentColor(red: 255, green: 0, blue: 128)
        status.apply(appearance: appearance {
            $0.appearance.glowIntensity = 1.5
            $0[agent: .ultron].accentColor = accent
        })
        XCTAssertEqual(status.hologram(for: .jarvis)?.style, HologramStyle(glowIntensity: 1.5))
        XCTAssertEqual(status.hologram(for: .ultron)?.style, HologramStyle(glowIntensity: 1.5, accent: accent))
    }

    func testDisplayNamesFeedAccessibilityAndToolTips() {
        let status = makeStatus()
        status.apply(appearance: appearance { $0[agent: .jarvis].displayName = "Claude" })
        status.apply(lanes: [AgentLane(mascot: .jarvis, state: .waiting), AgentLane(mascot: .ultron, state: .inactive)])
        let jarvis = status.hologram(for: .jarvis)
        XCTAssertEqual(jarvis?.accessibilityLabel(), "Claude: Esperando você")
        XCTAssertEqual(jarvis?.toolTip, "Claude")
        XCTAssertEqual(jarvis?.isAccessibilityElement(), true)
        XCTAssertEqual(status.hologram(for: .ultron)?.accessibilityLabel(), "ULTRON: Inativo")
        XCTAssertEqual(status.hologram(for: .ultron)?.isAccessibilityElement(), false, "agente fora da barra não é lido")

        status.apply(lanes: [AgentLane(mascot: .jarvis, state: .thinking), AgentLane(mascot: .ultron, state: .working)])
        XCTAssertEqual(jarvis?.accessibilityLabel(), "Claude: Pensando")
        XCTAssertEqual(status.hologram(for: .ultron)?.isAccessibilityElement(), true)
    }

    func testIdleAgentsStayOnTheBarWhenRequested() {
        var preferences = StarkBarPreferences()
        preferences.touchBar.showsIdleAgents = true
        preferences.bar.idleStyle = .ocultos
        let lanes = preferences.presentedLanes(from: [AgentLane(mascot: .jarvis, state: .idle), AgentLane(mascot: .ultron, state: .inactive)])
        let status = makeStatus()
        let window = attached(status)
        status.apply(appearance: TouchBarAppearance(preferences: preferences), reducesMotion: true)
        status.apply(lanes: lanes, reducesMotion: true)
        XCTAssertEqual(status.presentedMascots, [.jarvis, .ultron])
        _ = window
    }

    func testRestingHologramsOfIdleLanesHaveNoContinuousAnimation() throws {
        var preferences = StarkBarPreferences()
        preferences.touchBar.showsIdleAgents = true
        let status = makeStatus()
        let window = attached(status)
        status.apply(appearance: TouchBarAppearance(preferences: preferences), reducesMotion: false)
        status.apply(lanes: preferences.presentedLanes(from: AgentLane.allInactive), reducesMotion: false)
        XCTAssertEqual(status.visibleMascots.count, MascotKind.allCases.count)
        for mascot in status.visibleMascots {
            let hologram = try XCTUnwrap(status.hologram(for: mascot))
            XCTAssertTrue(hologram.isPresented)
            XCTAssertTrue(hologram.infiniteAnimationKeys.isEmpty, "\(mascot) em repouso")
        }

        status.apply(lanes: preferences.presentedLanes(from: [AgentLane(mascot: .jarvis, state: .working), AgentLane(mascot: .ultron, state: .idle)]), reducesMotion: false)
        XCTAssertFalse(try XCTUnwrap(status.hologram(for: .jarvis)).infiniteAnimationKeys.isEmpty)
        XCTAssertTrue(try XCTUnwrap(status.hologram(for: .ultron)).infiniteAnimationKeys.isEmpty)
        _ = window
    }

    func testTapOnAPresentedHologramReportsItsAgent() {
        let status = makeStatus()
        let window = attached(status)
        var taps: [MascotKind] = []
        status.onTap = { taps.append($0) }
        status.apply(lanes: both, reducesMotion: true)

        XCTAssertEqual(status.handleTap(at: NSPoint(x: 17, y: 15)), .jarvis)
        XCTAssertEqual(status.handleTap(at: NSPoint(x: 51, y: 15)), .ultron)
        XCTAssertEqual(status.handleTap(at: NSPoint(x: 51, y: 29)), .ultron)
        XCTAssertEqual(taps, [.jarvis, .ultron, .ultron])
        _ = window
    }

    func testTapOutsideThePresentedHologramsOrOnHiddenOnesDoesNothing() {
        let status = makeStatus()
        let window = attached(status)
        var taps: [MascotKind] = []
        status.onTap = { taps.append($0) }
        status.apply(lanes: [AgentLane(mascot: .jarvis, state: .working)], reducesMotion: true)

        XCTAssertNil(status.handleTap(at: NSPoint(x: 51, y: 15)), "ULTRON não está apresentado")
        XCTAssertNil(status.handleTap(at: NSPoint(x: 200, y: 15)))
        XCTAssertNil(status.handleTap(at: NSPoint(x: 17, y: -5)))
        XCTAssertTrue(taps.isEmpty)
        _ = window
    }

    func testTapFollowsTheChosenOrder() {
        let status = makeStatus()
        let window = attached(status)
        status.apply(appearance: appearance { $0.appearance.agentOrder = [.ultron, .jarvis] }, reducesMotion: true)
        status.apply(lanes: both, reducesMotion: true)
        XCTAssertEqual(status.mascot(at: NSPoint(x: 17, y: 15)), .ultron)
        XCTAssertEqual(status.mascot(at: NSPoint(x: 51, y: 15)), .jarvis)
        _ = window
    }

    func testTheGestureRecognizerIsInstalledForDirectTouches() throws {
        let status = makeStatus()
        let click = try XCTUnwrap(status.gestureRecognizers.compactMap { $0 as? NSClickGestureRecognizer }.first)
        XCTAssertEqual(click.numberOfClicksRequired, 1)
        XCTAssertEqual(click.allowedTouchTypes, [.direct])
    }

    func testControllerAppliesPreferencesToExistingAndFutureItems() throws {
        let controller = TouchBarController()
        let first = try XCTUnwrap(controller.touchBar(controller.touchBar, makeItemForIdentifier: TouchBarController.statusItemIdentifier) as? NSCustomTouchBarItem)
        var preferences = StarkBarPreferences()
        preferences.appearance.glowIntensity = 0.5
        preferences.appearance.agentOrder = [.ultron, .jarvis]
        preferences[agent: .jarvis].displayName = "Claude"
        controller.apply(preferences: preferences)

        let firstView = try XCTUnwrap(first.view as? TouchBarStatusView)
        XCTAssertEqual(firstView.currentAppearance, TouchBarAppearance(preferences: preferences))
        XCTAssertTrue(controller.statusViews.allSatisfy { $0.currentAppearance == TouchBarAppearance(preferences: preferences) })

        let second = try XCTUnwrap(controller.touchBar(controller.globalTouchBar, makeItemForIdentifier: TouchBarController.statusItemIdentifier) as? NSCustomTouchBarItem)
        let secondView = try XCTUnwrap(second.view as? TouchBarStatusView)
        XCTAssertEqual(secondView.currentAppearance, TouchBarAppearance(preferences: preferences))
        XCTAssertEqual(second.customizationLabel, "ULTRON · Claude · FRIDAY · EDITH · VISION")

        var taps: [MascotKind] = []
        controller.onTap = { taps.append($0) }
        XCTAssertNotNil(firstView.onTap)
        XCTAssertNotNil(secondView.onTap)
    }
}
