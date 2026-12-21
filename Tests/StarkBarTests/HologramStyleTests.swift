import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class HologramStyleTests: XCTestCase {
    private let frame = NSRect(x: 0, y: 0, width: 30, height: 30)

    private func haloCenterAlpha(_ view: HologramView) throws -> CGFloat {
        let colors = try XCTUnwrap(view.stack.haloLayer.colors as? [CGColor])
        return colors[0].alpha
    }

    private func coreAlphas(_ view: HologramView) throws -> [CGFloat] {
        try XCTUnwrap(view.stack.coreGlowLayer.colors as? [CGColor]).map(\.alpha)
    }

    private func shadowOpacities(_ view: HologramView) -> [Float] {
        view.geometryLayers.map(\.shadowOpacity)
    }

    func testStyleFromDefaultPreferencesIsTheStandardStyle() {
        for mascot in MascotKind.allCases {
            XCTAssertEqual(HologramStyle(preferences: .standard, mascot: mascot), .standard)
        }
        XCTAssertEqual(TouchBarAppearance(preferences: .standard), .standard)
    }

    func testGlowIsClampedStepwiseAndNonFiniteFallsBackToOne() {
        XCTAssertEqual(HologramStyle(glowIntensity: 1).glowIntensity, 1)
        XCTAssertEqual(HologramStyle(glowIntensity: 9).glowIntensity, 1.5)
        XCTAssertEqual(HologramStyle(glowIntensity: -3).glowIntensity, 0.5)
        XCTAssertEqual(HologramStyle(glowIntensity: .nan).glowIntensity, 1)
        XCTAssertEqual(HologramStyle(glowIntensity: 1.03).glowIntensity, 1.05, accuracy: 0.0001)
        XCTAssertEqual(HologramStyle(glowIntensity: 1.026).glowIntensity, HologramStyle(glowIntensity: 1.049).glowIntensity)
    }

    func testDefaultStyleKeepsTheOriginalGlowValues() throws {
        let plain = MascotKind.jarvis.makeHologramView()
        plain.apply(state: .thinking)
        let styled = MascotKind.jarvis.makeHologramView()
        styled.apply(style: .standard)
        styled.apply(state: .thinking)

        XCTAssertEqual(try haloCenterAlpha(plain), HologramTuning.haloCenterAlpha, accuracy: 0.0001)
        XCTAssertEqual(try haloCenterAlpha(styled), try haloCenterAlpha(plain))
        XCTAssertEqual(try coreAlphas(styled), try coreAlphas(plain))
        XCTAssertEqual(shadowOpacities(styled), shadowOpacities(plain))
        for (index, part) in styled.stack.parts.enumerated() {
            XCTAssertEqual(
                shadowOpacities(styled)[index],
                HologramTuning.strokeGlowOpacity * Float(part.spec.alpha)
            )
        }
    }

    func testGlowMultipliesHaloCoreAndStrokeShadowWithinCaps() throws {
        let dim = MascotKind.ultron.makeHologramView()
        dim.apply(style: HologramStyle(glowIntensity: 0.5))
        dim.apply(state: .thinking)
        let base = MascotKind.ultron.makeHologramView()
        base.apply(state: .thinking)
        let bright = MascotKind.ultron.makeHologramView()
        bright.apply(style: HologramStyle(glowIntensity: 1.5))
        bright.apply(state: .thinking)

        XCTAssertEqual(try haloCenterAlpha(dim), HologramTuning.haloCenterAlpha * 0.5, accuracy: 0.0001)
        XCTAssertEqual(try haloCenterAlpha(bright), HologramTuning.haloCenterAlpha * 1.5, accuracy: 0.0001)
        XCTAssertLessThan(try haloCenterAlpha(dim), try haloCenterAlpha(base))
        XCTAssertGreaterThan(try haloCenterAlpha(bright), try haloCenterAlpha(base))
        XCTAssertLessThan(try coreAlphas(dim)[0], try coreAlphas(base)[0])
        XCTAssertLessThanOrEqual(try coreAlphas(bright)[0], 1)
        XCTAssertLessThan(try coreAlphas(dim)[1], try coreAlphas(base)[1])
        let dimmed = shadowOpacities(dim)
        let original = shadowOpacities(base)
        let boosted = shadowOpacities(bright)
        for index in original.indices {
            XCTAssertLessThan(dimmed[index], original[index])
            XCTAssertGreaterThan(boosted[index], original[index])
            XCTAssertLessThanOrEqual(boosted[index], 1)
        }
    }

    func testUrgentHaloNeverExceedsTheScaledCap() throws {
        let view = MascotKind.jarvis.makeHologramView()
        view.apply(style: HologramStyle(glowIntensity: 1.5))
        view.apply(state: .waiting, urgency: .urgent)
        XCTAssertLessThanOrEqual(try haloCenterAlpha(view), HologramTuning.haloCenterCap * 1.5 + 0.0001)
        XCTAssertGreaterThan(try haloCenterAlpha(view), HologramTuning.haloCenterAlpha)
    }

    func testChangingGlowReappliesColorsOfTheCurrentState() throws {
        let view = MascotKind.jarvis.makeHologramView()
        view.apply(state: .working)
        let before = try haloCenterAlpha(view)
        view.apply(style: HologramStyle(glowIntensity: 1.5))
        XCTAssertEqual(try haloCenterAlpha(view), before * 1.5, accuracy: 0.0001)
        view.apply(style: .standard)
        XCTAssertEqual(try haloCenterAlpha(view), before, accuracy: 0.0001)
    }

    func testAccentChangesThinkingAndWorkingButNotTheSemanticStates() throws {
        let accent = AccentColor(red: 230, green: 40, blue: 160)
        func nucleus(_ state: AssistantState, accent: AccentColor?) throws -> CGColor {
            let view = MascotKind.jarvis.makeHologramView()
            view.apply(style: HologramStyle(accent: accent))
            view.apply(state: state)
            let colors = try XCTUnwrap(view.stack.nucleusLayer.colors as? [CGColor])
            return colors[2]
        }
        for state in [AssistantState.thinking, .working] {
            XCTAssertNotEqual(try nucleus(state, accent: accent), try nucleus(state, accent: nil), "\(state)")
        }
        for state in [AssistantState.waiting, .completed, .error, .inactive] {
            XCTAssertEqual(try nucleus(state, accent: accent), try nucleus(state, accent: nil), "\(state)")
        }
    }

    func testAccentColorsComeFromTheCachedPalette() throws {
        let accent = AccentColor(red: 10, green: 220, blue: 120)
        let view = MascotKind.ultron.makeHologramView()
        view.apply(style: HologramStyle(accent: accent))
        view.apply(state: .thinking)
        let colors = try XCTUnwrap(view.stack.nucleusLayer.colors as? [CGColor])
        let palette = AccentPalette.palette(for: accent)
        XCTAssertTrue(colors[2] === palette.core.cgColor())
    }

    func testRestingIdleHasNoContinuousAnimationAndActiveStatesStillDo() throws {
        try GraphicalSession.require()
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: true)

        func makeView(rests: Bool) -> HologramView {
            let view = MascotKind.ultron.makeHologramView()
            view.frame = frame
            window.contentView = view
            view.apply(style: HologramStyle(restsWhenIdle: rests))
            view.setPresented(true, animated: false)
            return view
        }

        let resting = makeView(rests: true)
        resting.apply(state: .idle, reducesMotion: false)
        XCTAssertTrue(resting.infiniteAnimationKeys.isEmpty)
        resting.apply(state: .inactive, reducesMotion: false)
        XCTAssertTrue(resting.infiniteAnimationKeys.isEmpty)
        resting.apply(state: .thinking, reducesMotion: false)
        XCTAssertFalse(resting.infiniteAnimationKeys.isEmpty)
        resting.apply(state: .idle, reducesMotion: false)
        XCTAssertTrue(resting.infiniteAnimationKeys.isEmpty, "voltar ao ocioso para as animações contínuas")

        let animated = makeView(rests: false)
        animated.apply(state: .idle, reducesMotion: false)
        XCTAssertFalse(animated.infiniteAnimationKeys.isEmpty)
    }

    func testIdleProfileIsTheLightestMovingProfile() {
        let idle = MascotAnimationProfile.idle
        XCTAssertFalse(idle.showsScanArc)
        XCTAssertFalse(idle.morphsGeometry)
        XCTAssertNil(idle.rippleDuration)
        XCTAssertFalse(idle.jitters)
        XCTAssertFalse(idle.playsCompletionBurst)
        XCTAssertGreaterThan(try XCTUnwrap(idle.pulseDuration), try XCTUnwrap(MascotAnimationProfile.thinking.pulseDuration))
    }
}
