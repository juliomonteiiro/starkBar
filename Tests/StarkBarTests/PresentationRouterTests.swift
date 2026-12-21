import XCTest
@testable import StarkBarCore

final class PresentationResolutionTests: XCTestCase {
    func testAutomaticPicksTouchBarOnlyWhenUsable() {
        let withBar = PresentationResolution.resolve(requested: .automatico, touchBarUsable: true)
        XCTAssertEqual(withBar, PresentationResolution(requested: .automatico, active: .touchBar, reason: .automaticWithTouchBar))
        let without = PresentationResolution.resolve(requested: .automatico, touchBarUsable: false)
        XCTAssertEqual(without, PresentationResolution(requested: .automatico, active: .hudFlutuante, reason: .automaticWithoutTouchBar))
    }

    func testExplicitChoicesAreKeptWhenAvailable() {
        for surface in [PresentationSurface.hudFlutuante, .barraDeMenus] {
            for usable in [true, false] {
                let resolution = PresentationResolution.resolve(requested: surface, touchBarUsable: usable)
                XCTAssertEqual(resolution.active, surface)
                XCTAssertEqual(resolution.reason, .chosen)
                XCTAssertFalse(resolution.fellBackFromTouchBar)
            }
        }
        let touchBar = PresentationResolution.resolve(requested: .touchBar, touchBarUsable: true)
        XCTAssertEqual(touchBar.active, .touchBar)
        XCTAssertEqual(touchBar.reason, .chosen)
    }

    func testTouchBarChosenButUnavailableFallsBackToTheHUD() {
        let resolution = PresentationResolution.resolve(requested: .touchBar, touchBarUsable: false)
        XCTAssertEqual(resolution.active, .hudFlutuante)
        XCTAssertEqual(resolution.requested, .touchBar)
        XCTAssertEqual(resolution.reason, .touchBarUnavailable)
        XCTAssertTrue(resolution.fellBackFromTouchBar)
    }

    func testResolutionAgreesWithThePreferenceHelper() {
        for surface in PresentationSurface.allCases {
            for usable in [true, false] where surface != .touchBar || usable {
                XCTAssertEqual(
                    PresentationResolution.resolve(requested: surface, touchBarUsable: usable).active,
                    surface.resolved(hasTouchBar: usable)
                )
            }
        }
    }

    func testEveryReasonHasAPortugueseExplanation() {
        let reasons: [PresentationResolution.Reason] = [.chosen, .automaticWithTouchBar, .automaticWithoutTouchBar, .touchBarUnavailable]
        let texts = reasons.map(Strings.Presentation.Reason.text)
        XCTAssertEqual(Set(texts).count, reasons.count)
        XCTAssertTrue(texts.allSatisfy { !$0.isEmpty })
        XCTAssertTrue(Strings.Presentation.Reason.touchBarUnavailable.contains("HUD"))
    }

    func testDiagnosticsValueNamesTheSurfaceAndTheReason() {
        let resolution = PresentationResolution.resolve(requested: .touchBar, touchBarUsable: false)
        let value = Strings.Presentation.Diagnostics.activeSurfaceValue(resolution)
        XCTAssertTrue(value.contains(Strings.Presentation.floatingHUD))
        XCTAssertTrue(value.contains(Strings.Presentation.Reason.touchBarUnavailable))
    }
}

@MainActor
final class PresentationRouterTests: XCTestCase {
    private var touchBar = FakePresentationSurface(.touchBar)
    private var hud = FakePresentationSurface(.hudFlutuante)
    private var menuBar = FakePresentationSurface(.barraDeMenus, staysPresentWhenIdle: true)
    private var probeCalls = 0
    private var hasTouchBar = true

    override func setUp() async throws {
        touchBar = FakePresentationSurface(.touchBar)
        hud = FakePresentationSurface(.hudFlutuante)
        menuBar = FakePresentationSurface(.barraDeMenus, staysPresentWhenIdle: true)
        probeCalls = 0
        hasTouchBar = true
    }

    private func makeRouter(_ surface: PresentationSurface = .automatico) -> PresentationRouter {
        PresentationRouter(
            touchBar: touchBar,
            factories: PresentationSurfaceFactories(makeHUD: { [hud] in hud }, makeMenuBar: { [menuBar] in menuBar }),
            preferences: presentationPreferences(surface: surface),
            probeTouchBar: { [unowned self] in
                probeCalls += 1
                return hasTouchBar
            }
        )
    }

    private let working = [AgentLane(mascot: .jarvis, state: .working)]

    func testAutomaticChoosesTheTouchBarWhenThereIsOne() {
        let router = makeRouter()
        XCTAssertEqual(router.activeSurface, .touchBar)
        router.update(lanes: working)
        router.present()
        XCTAssertEqual(touchBar.showCount, 1)
        XCTAssertEqual(hud.showCount, 0)
        XCTAssertEqual(touchBar.receivedLanes.last, working)
    }

    func testAutomaticFallsBackToTheHUDWithoutATouchBar() {
        hasTouchBar = false
        let router = makeRouter()
        XCTAssertEqual(router.activeSurface, .hudFlutuante)
        XCTAssertEqual(router.resolution.reason, .automaticWithoutTouchBar)
        router.update(lanes: working)
        router.present()
        XCTAssertEqual(hud.showCount, 1)
        XCTAssertEqual(touchBar.showCount, 0)
        XCTAssertEqual(hud.receivedLanes.last, working, "a superfície recém-criada recebe as lanes atuais")
    }

    func testTouchBarChosenButUnavailableUsesTheHUDAndExplainsWhy() {
        hasTouchBar = false
        let router = makeRouter(.touchBar)
        XCTAssertEqual(router.activeSurface, .hudFlutuante)
        XCTAssertEqual(router.resolution.reason, .touchBarUnavailable)
    }

    func testChangingThePreferenceSwitchesSurfaceInRealTime() {
        let router = makeRouter(.touchBar)
        var changes: [PresentationResolution] = []
        router.onResolutionChange = { changes.append($0) }
        router.update(lanes: working)
        router.present()
        XCTAssertTrue(touchBar.isPresented)

        router.apply(preferences: presentationPreferences(surface: .hudFlutuante))
        XCTAssertEqual(router.activeSurface, .hudFlutuante)
        XCTAssertFalse(touchBar.isPresented)
        XCTAssertTrue(hud.isPresented, "o que estava visível passa para a nova superfície")
        XCTAssertEqual(hud.receivedLanes.last, working)

        router.apply(preferences: presentationPreferences(surface: .barraDeMenus))
        XCTAssertEqual(router.activeSurface, .barraDeMenus)
        XCTAssertFalse(hud.isPresented)
        XCTAssertTrue(menuBar.isPresented)

        router.apply(preferences: presentationPreferences(surface: .touchBar))
        XCTAssertEqual(router.activeSurface, .touchBar)
        XCTAssertFalse(menuBar.isPresented)
        XCTAssertTrue(touchBar.isPresented)
        XCTAssertEqual(changes.map(\.active), [.hudFlutuante, .barraDeMenus, .touchBar])
    }

    func testSwitchingWhileNothingIsVisibleDoesNotShowTransientSurfaces() {
        let router = makeRouter(.touchBar)
        router.apply(preferences: presentationPreferences(surface: .hudFlutuante))
        XCTAssertEqual(hud.showCount, 0)
        router.apply(preferences: presentationPreferences(surface: .barraDeMenus))
        XCTAssertEqual(menuBar.showCount, 1, "a barra de menus fica sempre presente")
    }

    func testAvailabilityIsProbedOnlyWhenTheRequestedSurfaceChanges() {
        let router = makeRouter(.automatico)
        XCTAssertEqual(probeCalls, 1)
        router.apply(preferences: presentationPreferences(surface: .automatico, position: .topLeft))
        XCTAssertEqual(probeCalls, 1)
        router.apply(preferences: presentationPreferences(surface: .touchBar))
        XCTAssertEqual(probeCalls, 2)
    }

    func testRefreshingAvailabilityReroutesWhenTheTouchBarDisappears() {
        let router = makeRouter(.touchBar)
        router.update(lanes: working)
        router.present()
        hasTouchBar = false
        router.refreshTouchBarAvailability()
        XCTAssertEqual(router.activeSurface, .hudFlutuante)
        XCTAssertEqual(router.resolution.reason, .touchBarUnavailable)
        XCTAssertTrue(hud.isPresented)
        XCTAssertFalse(touchBar.isPresented)
    }

    func testDismissHidesTransientSurfacesButNotTheMenuBar() {
        let router = makeRouter(.touchBar)
        router.present()
        router.dismiss()
        XCTAssertEqual(touchBar.hideCount, 1)

        router.apply(preferences: presentationPreferences(surface: .barraDeMenus))
        let hidesBefore = menuBar.hideCount
        router.dismiss()
        XCTAssertEqual(menuBar.hideCount, hidesBefore)
        XCTAssertTrue(menuBar.isPresented)
    }

    func testOnlyCreatedSurfacesReceiveUpdatesAndSecondaryOnesAreCreatedLazily() {
        var created = 0
        let router = PresentationRouter(
            touchBar: touchBar,
            factories: PresentationSurfaceFactories(makeHUD: { [hud] in
                created += 1
                return hud
            }, makeMenuBar: nil),
            preferences: presentationPreferences(surface: .touchBar)
        )
        router.update(lanes: working)
        router.pulseActivity(for: .jarvis)
        XCTAssertEqual(created, 0)
        XCTAssertEqual(touchBar.pulses, [.jarvis])
        router.apply(preferences: presentationPreferences(surface: .hudFlutuante))
        XCTAssertEqual(created, 1)
    }

    func testEffectsAndMotionReachEverySurface() {
        let router = makeRouter(.touchBar)
        router.apply(preferences: presentationPreferences(surface: .hudFlutuante))
        router.refreshMotion()
        router.pulseActivity(for: .ultron)
        router.glitchFailure(for: .friday)
        for surface in [touchBar, hud] {
            XCTAssertEqual(surface.motionRefreshCount, 1)
            XCTAssertEqual(surface.pulses, [.ultron])
            XCTAssertEqual(surface.glitches, [.friday])
        }
    }

    func testTapHandlerIsSharedByEverySurfaceIncludingLateOnes() {
        let router = makeRouter(.touchBar)
        var taps: [MascotKind] = []
        router.onTap = { taps.append($0) }
        router.apply(preferences: presentationPreferences(surface: .hudFlutuante))
        touchBar.onTap?(.jarvis)
        hud.onTap?(.vision)
        XCTAssertEqual(taps, [.jarvis, .vision])
    }

    func testSurfacesWithoutFactoryFallBackToTheTouchBar() {
        let router = PresentationRouter(
            touchBar: touchBar,
            factories: .touchBarOnly,
            preferences: presentationPreferences(surface: .hudFlutuante)
        )
        XCTAssertEqual(router.activeSurface, .touchBar)
        router.present()
        XCTAssertEqual(touchBar.showCount, 1)
    }

    func testHideSecondarySurfacesLeavesTheTouchBarAlone() {
        let router = makeRouter(.touchBar)
        router.apply(preferences: presentationPreferences(surface: .hudFlutuante))
        router.hideSecondarySurfaces()
        XCTAssertEqual(touchBar.hideCount, 1, "só a troca de superfície escondeu a Touch Bar")
        XCTAssertGreaterThanOrEqual(hud.hideCount, 1)
    }
}
