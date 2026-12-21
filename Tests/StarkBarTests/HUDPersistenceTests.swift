import AppKit
import XCTest
@testable import StarkBarCore

final class HUDPersistedPreferencesTests: XCTestCase {
    private func decode(_ json: String) throws -> PresentationPreferences {
        try JSONDecoder().decode(PresentationPreferences.self, from: Data(json.utf8))
    }

    func testDefaultsAreVisibleWithoutADraggedPosition() {
        let preferences = PresentationPreferences()
        XCTAssertFalse(preferences.hudHidden)
        XCTAssertNil(preferences.hudOrigin)
    }

    func testLegacyDocumentsWithoutTheNewFieldsStillDecodeWithDefaults() throws {
        let decoded = try decode(#"{"surface":"hudFlutuante","hudPosition":"topRight","hudSize":"large"}"#)
        XCTAssertEqual(decoded.surface, .hudFlutuante)
        XCTAssertEqual(decoded.hudPosition, .topRight)
        XCTAssertEqual(decoded.hudSize, .large)
        XCTAssertFalse(decoded.hudHidden)
        XCTAssertNil(decoded.hudOrigin)
    }

    func testRoundTripKeepsHiddenFlagAndDraggedOrigin() throws {
        let original = PresentationPreferences(
            surface: .hudFlutuante,
            hudPosition: .topLeft,
            hudSize: .small,
            hudHidden: true,
            hudOrigin: HUDOrigin(x: 120.5, y: -30)
        )
        let data = try JSONEncoder().encode(original)
        XCTAssertEqual(try JSONDecoder().decode(PresentationPreferences.self, from: data), original)
    }

    func testAbsentOriginIsNotEncodedAsNull() throws {
        let data = try JSONEncoder().encode(PresentationPreferences())
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(text.contains("hudOrigin"))
        XCTAssertTrue(text.contains("hudHidden"))
    }

    func testInvalidFieldsFallBackToDefaultsWithoutFailingTheDecode() throws {
        let wrongTypes = try decode(#"{"hudHidden":"sim","hudOrigin":{"x":"a","y":2}}"#)
        XCTAssertFalse(wrongTypes.hudHidden)
        XCTAssertNil(wrongTypes.hudOrigin)
        let outOfRange = try decode(#"{"hudOrigin":{"x":1e12,"y":0}}"#)
        XCTAssertNil(outOfRange.hudOrigin)
    }

    func testSanitizingDropsNonFiniteAndAbsurdOrigins() {
        var preferences = PresentationPreferences(hudOrigin: HUDOrigin(x: .nan, y: 0))
        XCTAssertNil(preferences.sanitized().hudOrigin)
        preferences.hudOrigin = HUDOrigin(x: 0, y: .infinity)
        XCTAssertNil(preferences.sanitized().hudOrigin)
        preferences.hudOrigin = HUDOrigin(x: 2 * HUDOrigin.limit, y: 0)
        XCTAssertNil(preferences.sanitized().hudOrigin)
        preferences.hudOrigin = HUDOrigin(x: -400, y: 900)
        XCTAssertEqual(preferences.sanitized().hudOrigin, HUDOrigin(x: -400, y: 900))
    }

    func testFullPreferencesSanitizeTheOrigin() {
        var preferences = StarkBarPreferences()
        preferences.presentation = PresentationPreferences(hudHidden: true, hudOrigin: HUDOrigin(x: .nan, y: 1))
        let sanitized = preferences.sanitized()
        XCTAssertTrue(sanitized.presentation.hudHidden)
        XCTAssertNil(sanitized.presentation.hudOrigin)
    }

    func testExportImportRoundTripKeepsTheHUDState() throws {
        var preferences = StarkBarPreferences()
        preferences.presentation = PresentationPreferences(
            surface: .hudFlutuante, hudPosition: .bottomRight, hudSize: .medium, hudHidden: true, hudOrigin: HUDOrigin(x: 300, y: 200)
        )
        let data = try PreferencesArchive.encode(preferences, exportedAt: Date(timeIntervalSince1970: 1_800_000_000))
        let imported = try PreferencesArchive.decode(data)
        XCTAssertEqual(imported.presentation, preferences.presentation)
    }

    func testImportingAnArchiveWithABogusOriginDiscardsOnlyThatField() throws {
        var preferences = StarkBarPreferences()
        preferences.presentation = PresentationPreferences(surface: .hudFlutuante, hudHidden: true, hudOrigin: HUDOrigin(x: 10, y: 10))
        let data = try PreferencesArchive.encode(preferences, exportedAt: Date(timeIntervalSince1970: 1_800_000_000))
        let tampered = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\"x\" : 10", with: "\"x\" : 9e15")
        let imported = try PreferencesArchive.decode(Data(tampered.utf8))
        XCTAssertEqual(imported.presentation.surface, .hudFlutuante)
        XCTAssertTrue(imported.presentation.hudHidden)
        XCTAssertNil(imported.presentation.hudOrigin)
    }

    func testResettingBehaviorClearsTheHUDState() {
        var preferences = StarkBarPreferences()
        preferences.presentation = PresentationPreferences(hudHidden: true, hudOrigin: HUDOrigin(x: 5, y: 6))
        preferences.reset(.behavior)
        XCTAssertEqual(preferences.presentation, PresentationPreferences())
    }

    func testSchemaVersionIsUnchanged() {
        XCTAssertEqual(StarkBarPreferences.currentSchemaVersion, 5)
    }
}

@MainActor
final class FloatingHUDPersistenceTests: XCTestCase {
    private let displays = FakeDisplays([FakeDisplays.laptop])
    private let center = NotificationCenter()

    private func makeHUD() -> FloatingHUDController {
        FloatingHUDController(
            environment: PresentationTestEnvironment.hologram(reducesMotion: true),
            displays: displays,
            notificationCenter: center
        )
    }

    private func preferences(_ presentation: PresentationPreferences) -> StarkBarPreferences {
        var preferences = StarkBarPreferences()
        preferences.presentation = presentation
        return preferences
    }

    func testFirstApplyRestoresHiddenFlagAndOriginWithoutReportingThem() {
        let hud = makeHUD()
        var reports: [FloatingHUDController.PersistedState] = []
        hud.onPersistedStateChange = { reports.append($0) }
        hud.apply(preferences: preferences(PresentationPreferences(
            surface: .hudFlutuante, hudPosition: .topRight, hudHidden: true, hudOrigin: HUDOrigin(x: 80, y: 120)
        )))
        XCTAssertTrue(hud.isHiddenByUser)
        XCTAssertEqual(hud.panelFrame.origin, CGPoint(x: 80, y: 120))
        XCTAssertTrue(reports.isEmpty)
    }

    func testAStoredOriginOffScreenIsClampedToTheVisibleArea() {
        let hud = makeHUD()
        hud.apply(preferences: preferences(PresentationPreferences(hudOrigin: HUDOrigin(x: 90_000, y: -5_000))))
        let visible = FakeDisplays.laptop.visibleFrame
        XCTAssertTrue(visible.contains(hud.panelFrame.origin))
        XCTAssertLessThanOrEqual(hud.panelFrame.maxX, visible.maxX)
        XCTAssertGreaterThanOrEqual(hud.panelFrame.minY, visible.minY)
    }

    func testUserHideIsReportedOnceAndNotEchoedBackWhenTheStoreReappliesIt() {
        let hud = makeHUD()
        var reports: [FloatingHUDController.PersistedState] = []
        hud.onPersistedStateChange = { reports.append($0) }
        hud.apply(preferences: preferences(PresentationPreferences()))
        hud.isHiddenByUser = true
        XCTAssertEqual(reports, [FloatingHUDController.PersistedState(hidden: true, origin: nil)])

        hud.apply(preferences: preferences(PresentationPreferences(hudHidden: true)))
        XCTAssertEqual(reports.count, 1)
        XCTAssertTrue(hud.isHiddenByUser)
    }

    func testExternalChangesToTheHiddenFlagAreAdoptedAndNotifyTheMenu() {
        let hud = makeHUD()
        var menuStates: [Bool] = []
        var reports: [FloatingHUDController.PersistedState] = []
        hud.onUserVisibilityChange = { menuStates.append($0) }
        hud.onPersistedStateChange = { reports.append($0) }
        hud.apply(preferences: preferences(PresentationPreferences()))
        hud.apply(preferences: preferences(PresentationPreferences(hudHidden: true)))
        XCTAssertTrue(hud.isHiddenByUser)
        XCTAssertEqual(menuStates, [true])
        hud.apply(preferences: preferences(PresentationPreferences(hudHidden: false)))
        XCTAssertFalse(hud.isHiddenByUser)
        XCTAssertEqual(menuStates, [true, false])
        XCTAssertTrue(reports.isEmpty)
    }

    func testDraggingReportsTheNewOriginOnlyAfterTheDebounceOrFlush() {
        let hud = makeHUD()
        var reports: [FloatingHUDController.PersistedState] = []
        hud.onPersistedStateChange = { reports.append($0) }
        hud.apply(preferences: preferences(PresentationPreferences()))
        hud.panel.setFrameOrigin(CGPoint(x: 140, y: 160))
        center.post(name: NSWindow.didMoveNotification, object: hud.panel)
        XCTAssertTrue(reports.isEmpty)
        hud.flushPersistedState()
        XCTAssertEqual(reports, [FloatingHUDController.PersistedState(hidden: false, origin: CGPoint(x: 140, y: 160))])
        hud.flushPersistedState()
        XCTAssertEqual(reports.count, 1)
    }

    func testResettingThePositionClearsAndReportsTheStoredOrigin() {
        let hud = makeHUD()
        var reports: [FloatingHUDController.PersistedState] = []
        hud.apply(preferences: preferences(PresentationPreferences(hudOrigin: HUDOrigin(x: 80, y: 120))))
        hud.onPersistedStateChange = { reports.append($0) }
        hud.resetDraggedPosition()
        XCTAssertEqual(reports, [FloatingHUDController.PersistedState(hidden: false, origin: nil)])
        XCTAssertNotEqual(hud.panelFrame.origin, CGPoint(x: 80, y: 120))
    }

    func testChangingThePresetPositionDropsTheDraggedOrigin() {
        let hud = makeHUD()
        var reports: [FloatingHUDController.PersistedState] = []
        hud.apply(preferences: preferences(PresentationPreferences(hudPosition: .bottomCenter, hudOrigin: HUDOrigin(x: 80, y: 120))))
        hud.onPersistedStateChange = { reports.append($0) }
        hud.apply(preferences: preferences(PresentationPreferences(hudPosition: .topLeft, hudOrigin: HUDOrigin(x: 80, y: 120))))
        XCTAssertEqual(reports, [FloatingHUDController.PersistedState(hidden: false, origin: nil)])
        XCTAssertNotEqual(hud.panelFrame.origin, CGPoint(x: 80, y: 120))
    }
}

@MainActor
final class FloatingHUDMouseTests: XCTestCase {
    private func makeHUD() -> FloatingHUDController {
        let hud = FloatingHUDController(
            environment: PresentationTestEnvironment.hologram(reducesMotion: true),
            displays: FakeDisplays([FakeDisplays.laptop]),
            notificationCenter: NotificationCenter()
        )
        hud.update(lanes: [AgentLane(mascot: .jarvis, state: .working), AgentLane(mascot: .ultron, state: .thinking)])
        return hud
    }

    private func event(_ type: NSEvent.EventType, at point: NSPoint, in hud: FloatingHUDController) throws -> NSEvent {
        let inWindow = hud.statusView.convert(point, to: nil)
        return try XCTUnwrap(NSEvent.mouseEvent(
            with: type,
            location: inWindow,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: hud.panel.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        ))
    }

    func testTheHUDStatusViewAcceptsMouseTapsButTheTouchBarViewDoesNot() {
        XCTAssertTrue(makeHUD().statusView.acceptsMouseTaps)
        let touchBarView = TouchBarStatusView(environment: PresentationTestEnvironment.hologram(reducesMotion: true))
        XCTAssertFalse(touchBarView.acceptsMouseTaps)
        XCTAssertTrue(touchBarView.mouseDownCanMoveWindow)
    }

    func testClickingAHologramWithTheMouseDispatchesTheAgentTap() throws {
        let hud = makeHUD()
        var taps: [MascotKind] = []
        hud.onTap = { taps.append($0) }
        let point = NSPoint(x: 51, y: 15)
        hud.statusView.mouseDown(with: try event(.leftMouseDown, at: point, in: hud))
        XCTAssertTrue(taps.isEmpty)
        hud.statusView.mouseUp(with: try event(.leftMouseUp, at: point, in: hud))
        XCTAssertEqual(taps, [.ultron])
    }

    func testClickingEmptyAreaDispatchesNothing() throws {
        let hud = makeHUD()
        var taps: [MascotKind] = []
        hud.onTap = { taps.append($0) }
        let point = NSPoint(x: -60, y: 1)
        hud.statusView.mouseDown(with: try event(.leftMouseDown, at: point, in: hud))
        hud.statusView.mouseUp(with: try event(.leftMouseUp, at: point, in: hud))
        XCTAssertTrue(taps.isEmpty)
    }

    func testDraggingBeyondTheThresholdDoesNotCountAsATap() throws {
        let hud = makeHUD()
        hud.isDraggable = false
        var taps: [MascotKind] = []
        hud.onTap = { taps.append($0) }
        let start = NSPoint(x: 17, y: 15)
        hud.statusView.mouseDown(with: try event(.leftMouseDown, at: start, in: hud))
        hud.statusView.mouseDragged(with: try event(.leftMouseDragged, at: NSPoint(x: 30, y: 15), in: hud))
        hud.statusView.mouseUp(with: try event(.leftMouseUp, at: NSPoint(x: 30, y: 15), in: hud))
        XCTAssertTrue(taps.isEmpty)
    }

    func testMouseHitTestingRoutesToTheStatusViewSoHologramsDoNotSwallowClicks() {
        let hud = makeHUD()
        let inside = NSPoint(x: 17, y: 15)
        let superPoint = hud.statusView.convert(inside, to: hud.statusView.superview)
        XCTAssertTrue(hud.statusView.hitTest(superPoint) === hud.statusView)
        XCTAssertFalse(hud.statusView.mouseDownCanMoveWindow)
    }
}
