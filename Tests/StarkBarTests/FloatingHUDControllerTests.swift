import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class HUDLayoutTests: XCTestCase {
    private let visible = CGRect(x: 0, y: 80, width: 1440, height: 795)
    private let panel = CGSize(width: 200, height: 76)

    func testEverySixthPositionAnchorsInsideTheVisibleFrameWithAMargin() {
        let margin = HUDLayout.screenMargin
        let expected: [HUDPosition: CGPoint] = [
            .topLeft: CGPoint(x: margin, y: visible.maxY - margin - panel.height),
            .topCenter: CGPoint(x: (visible.width - panel.width) / 2, y: visible.maxY - margin - panel.height),
            .topRight: CGPoint(x: visible.maxX - margin - panel.width, y: visible.maxY - margin - panel.height),
            .bottomLeft: CGPoint(x: margin, y: visible.minY + margin),
            .bottomCenter: CGPoint(x: (visible.width - panel.width) / 2, y: visible.minY + margin),
            .bottomRight: CGPoint(x: visible.maxX - margin - panel.width, y: visible.minY + margin)
        ]
        XCTAssertEqual(expected.count, HUDPosition.allCases.count)
        for position in HUDPosition.allCases {
            XCTAssertEqual(HUDLayout.origin(for: position, panelSize: panel, in: visible), expected[position], "\(position)")
        }
    }

    func testZoomFollowsTheConfiguredSizeScale() {
        XCTAssertEqual(HUDLayout.zoom(for: .small), HUDLayout.baseZoom * 0.8, accuracy: 0.0001)
        XCTAssertEqual(HUDLayout.zoom(for: .medium), HUDLayout.baseZoom, accuracy: 0.0001)
        XCTAssertEqual(HUDLayout.zoom(for: .large), HUDLayout.baseZoom * 1.25, accuracy: 0.0001)
    }

    func testPanelSizeAddsPaddingAroundTheZoomedContent() {
        let size = HUDLayout.panelSize(content: CGSize(width: 100, height: 30), zoom: 2)
        XCTAssertEqual(size, CGSize(width: 200 + HUDLayout.contentPadding * 2, height: 60 + HUDLayout.contentPadding * 2))
    }

    func testDisplayChoiceUsesTheScreenHoldingTheRectAndFallsBackToTheFirst() {
        let displays = [FakeDisplays.laptop, FakeDisplays.external]
        XCTAssertEqual(HUDLayout.display(containing: nil, in: displays), FakeDisplays.laptop)
        XCTAssertEqual(HUDLayout.display(containing: CGRect(x: 2000, y: 500, width: 100, height: 50), in: displays), FakeDisplays.external)
        XCTAssertEqual(HUDLayout.display(containing: CGRect(x: 100, y: 100, width: 100, height: 50), in: displays), FakeDisplays.laptop)
        XCTAssertEqual(HUDLayout.display(containing: CGRect(x: 9000, y: 9000, width: 10, height: 10), in: displays), FakeDisplays.laptop)
        XCTAssertNil(HUDLayout.display(containing: nil, in: []))
    }

    func testClampingKeepsADraggedPanelOnScreen() {
        let origin = HUDLayout.clamped(origin: CGPoint(x: 5000, y: -400), panelSize: panel, in: visible)
        XCTAssertEqual(origin, CGPoint(x: visible.maxX - panel.width, y: visible.minY))
        XCTAssertEqual(HUDLayout.clamped(origin: CGPoint(x: 10, y: 100), panelSize: panel, in: visible), CGPoint(x: 10, y: 100))
    }
}

@MainActor
final class FloatingHUDControllerTests: XCTestCase {
    private var displays = FakeDisplays([FakeDisplays.laptop])
    private let working = [AgentLane(mascot: .jarvis, state: .working), AgentLane(mascot: .ultron, state: .thinking)]

    private func makeHUD(reducesMotion: Bool = true, center: NotificationCenter = NotificationCenter()) -> FloatingHUDController {
        FloatingHUDController(
            environment: PresentationTestEnvironment.hologram(reducesMotion: reducesMotion),
            displays: displays,
            notificationCenter: center
        )
    }

    func testPanelNeverStealsFocusAndFollowsTheUserAcrossSpaces() {
        let panel = makeHUD().panel
        XCTAssertFalse(panel.canBecomeKey)
        XCTAssertFalse(panel.canBecomeMain)
        XCTAssertTrue(panel.styleMask.contains(.nonactivatingPanel))
        XCTAssertTrue(panel.isFloatingPanel)
        XCTAssertEqual(panel.level, .floating)
        XCTAssertFalse(panel.hidesOnDeactivate)
        XCTAssertTrue(panel.collectionBehavior.contains(.canJoinAllSpaces))
        XCTAssertTrue(panel.collectionBehavior.contains(.fullScreenAuxiliary))
        XCTAssertFalse(panel.isOpaque)
    }

    func testHostsTheSameStatusViewUsedByTheTouchBar() {
        let hud = makeHUD()
        XCTAssertTrue(hud.panel.contentView?.allDescendants.contains(hud.statusView) == true)
        XCTAssertEqual(hud.statusView.descendants(of: HologramView.self).count, MascotKind.allCases.count)
    }

    func testPositionComesFromThePreferenceAndUsesTheVisibleFrame() {
        let hud = makeHUD()
        for position in HUDPosition.allCases {
            hud.apply(preferences: presentationPreferences(position: position))
            hud.update(lanes: working)
            let expected = HUDLayout.origin(for: position, panelSize: hud.panelFrame.size, in: FakeDisplays.laptop.visibleFrame)
            XCTAssertEqual(hud.panelFrame.origin, expected, "\(position)")
            XCTAssertTrue(FakeDisplays.laptop.visibleFrame.contains(hud.panelFrame))
        }
    }

    func testScaleFollowsTheConfiguredSize() throws {
        let hud = makeHUD()
        hud.update(lanes: working)
        var widths: [HUDSize: CGFloat] = [:]
        for size in HUDSize.allCases {
            hud.apply(preferences: presentationPreferences(size: size))
            XCTAssertEqual(hud.zoom, HUDLayout.zoom(for: size), accuracy: 0.0001)
            widths[size] = hud.panelFrame.width
            let content = hud.statusView.intrinsicContentSize
            XCTAssertEqual(hud.panelFrame.size, HUDLayout.panelSize(content: content, zoom: hud.zoom))
        }
        XCTAssertLessThan(try XCTUnwrap(widths[.small]), try XCTUnwrap(widths[.medium]))
        XCTAssertLessThan(try XCTUnwrap(widths[.medium]), try XCTUnwrap(widths[.large]))
    }

    func testZoomedContentKeepsNativeCoordinatesForHologramsAndTaps() {
        let hud = makeHUD()
        hud.apply(preferences: presentationPreferences(size: .large))
        hud.update(lanes: working)
        let host = hud.statusView.superview as? HUDZoomHostView
        XCTAssertEqual(host?.bounds.size, hud.statusView.intrinsicContentSize)
        XCTAssertEqual(host?.frame.width, hud.statusView.intrinsicContentSize.width * hud.zoom)
        XCTAssertEqual(hud.statusView.frame.size, hud.statusView.intrinsicContentSize)
    }

    func testPanelGrowsAndShrinksWithTheNumberOfVisibleAgents() {
        let hud = makeHUD()
        hud.update(lanes: [AgentLane(mascot: .jarvis, state: .working)])
        let one = hud.panelFrame.width
        hud.update(lanes: working)
        XCTAssertGreaterThan(hud.panelFrame.width, one)
    }

    func testPositionFollowsTheDisplayWhenScreensChange() {
        let center = NotificationCenter()
        let hud = makeHUD(center: center)
        hud.apply(preferences: presentationPreferences(position: .topRight))
        hud.update(lanes: working)
        let before = hud.panelFrame.origin

        displays.displays = [DisplayGeometry(
            frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
            visibleFrame: CGRect(x: 0, y: 0, width: 1920, height: 1055)
        )]
        center.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)

        XCTAssertNotEqual(hud.panelFrame.origin, before)
        XCTAssertEqual(
            hud.panelFrame.origin,
            HUDLayout.origin(for: .topRight, panelSize: hud.panelFrame.size, in: displays.displays[0].visibleFrame)
        )
    }

    func testDraggedPositionSticksUntilThePreferenceChanges() {
        let center = NotificationCenter()
        let hud = makeHUD(center: center)
        hud.apply(preferences: presentationPreferences(position: .bottomCenter))
        hud.update(lanes: working)
        let preset = hud.panelFrame.origin

        hud.panel.setFrameOrigin(CGPoint(x: 300, y: 300))
        center.post(name: NSWindow.didMoveNotification, object: hud.panel)
        hud.update(lanes: working)
        XCTAssertEqual(hud.panelFrame.origin, CGPoint(x: 300, y: 300))

        hud.apply(preferences: presentationPreferences(position: .bottomCenter))
        XCTAssertEqual(hud.panelFrame.origin, CGPoint(x: 300, y: 300), "mesma preferência mantém o arraste")

        hud.apply(preferences: presentationPreferences(position: .topLeft))
        XCTAssertNotEqual(hud.panelFrame.origin, CGPoint(x: 300, y: 300))

        hud.apply(preferences: presentationPreferences(position: .bottomCenter))
        XCTAssertEqual(hud.panelFrame.origin, preset)
    }

    func testDraggedPositionIsClampedWhenTheScreenGetsSmaller() {
        let center = NotificationCenter()
        let hud = makeHUD(center: center)
        hud.update(lanes: working)
        hud.panel.setFrameOrigin(CGPoint(x: 1300, y: 600))
        center.post(name: NSWindow.didMoveNotification, object: hud.panel)

        let small = DisplayGeometry(frame: CGRect(x: 0, y: 0, width: 800, height: 600), visibleFrame: CGRect(x: 0, y: 0, width: 800, height: 580))
        displays.displays = [small]
        center.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        XCTAssertTrue(small.visibleFrame.contains(hud.panelFrame))
    }

    func testDraggingCanBeDisabled() {
        let hud = makeHUD()
        XCTAssertTrue(hud.panel.isMovableByWindowBackground)
        hud.isDraggable = false
        XCTAssertFalse(hud.panel.isMovableByWindowBackground)
    }

    func testTapOnAHologramDispatchesTheAgent() {
        let hud = makeHUD()
        var taps: [MascotKind] = []
        hud.onTap = { taps.append($0) }
        hud.update(lanes: working)
        XCTAssertEqual(hud.statusView.handleTap(at: NSPoint(x: 17, y: 15)), .jarvis)
        XCTAssertEqual(hud.statusView.handleTap(at: NSPoint(x: 51, y: 15)), .ultron)
        XCTAssertEqual(taps, [.jarvis, .ultron])
    }

    func testVisibilityFollowsPresenceAndUserChoice() throws {
        try GraphicalSession.require()
        let hud = makeHUD()
        var userChanges: [Bool] = []
        hud.onUserVisibilityChange = { userChanges.append($0) }
        hud.update(lanes: working)
        XCTAssertFalse(hud.isPresented)

        hud.show()
        XCTAssertTrue(hud.panel.isVisible)
        XCTAssertTrue(hud.isPresented)
        XCTAssertEqual(hud.panel.alphaValue, 1)

        hud.toggleVisibilityByUser()
        XCTAssertFalse(hud.panel.isVisible)
        XCTAssertTrue(hud.isHiddenByUser)

        hud.show()
        XCTAssertFalse(hud.panel.isVisible, "o usuário escondeu: novos eventos não reabrem")

        hud.toggleVisibilityByUser()
        XCTAssertTrue(hud.panel.isVisible)
        hud.hide()
        XCTAssertFalse(hud.panel.isVisible)
        XCTAssertEqual(userChanges, [true, false])
    }

    func testReducedMotionShowsAndHidesWithoutFading() throws {
        try GraphicalSession.require()
        let hud = makeHUD(reducesMotion: true)
        hud.update(lanes: working)
        hud.show()
        XCTAssertEqual(hud.panel.alphaValue, 1)
        hud.hide()
        XCTAssertFalse(hud.panel.isVisible)
        XCTAssertEqual(hud.panel.alphaValue, 0)
    }

    func testFullMotionStillOrdersThePanelInImmediately() throws {
        try GraphicalSession.require()
        let hud = makeHUD(reducesMotion: false)
        hud.update(lanes: working)
        hud.show()
        XCTAssertTrue(hud.panel.isVisible)
        hud.hide()
    }

    func testRecoverReplacesThePanelOnlyWhenItShouldBeVisible() throws {
        try GraphicalSession.require()
        let hud = makeHUD()
        hud.update(lanes: working)
        hud.recover()
        XCTAssertFalse(hud.panel.isVisible)
        hud.show()
        hud.panel.setFrameOrigin(CGPoint(x: -500, y: -500))
        hud.recover()
        XCTAssertTrue(FakeDisplays.laptop.visibleFrame.contains(hud.panelFrame))
    }

    func testPreferencesReachTheHostedStatusView() {
        let hud = makeHUD()
        var preferences = presentationPreferences()
        preferences.appearance.agentOrder = [.vision, .jarvis, .ultron, .friday, .edith]
        hud.apply(preferences: preferences)
        XCTAssertEqual(hud.statusView.currentAppearance.order.first, .vision)
    }
}
