import AppKit
import XCTest
@testable import StarkBarCore

final class AccentPaletteTests: XCTestCase {
    private static let accents: [(String, AccentColor)] = [
        ("preto", AccentColor(red: 0, green: 0, blue: 0)),
        ("quase preto", AccentColor(red: 1, green: 1, blue: 1)),
        ("branco", AccentColor(red: 255, green: 255, blue: 255)),
        ("cinza escuro", AccentColor(red: 40, green: 40, blue: 40)),
        ("azul puro", AccentColor(red: 0, green: 0, blue: 255)),
        ("azul marinho", AccentColor(red: 0, green: 0, blue: 90)),
        ("vermelho escuro", AccentColor(red: 80, green: 0, blue: 0)),
        ("vermelho", AccentColor(red: 255, green: 0, blue: 0)),
        ("verde", AccentColor(red: 0, green: 255, blue: 0)),
        ("magenta", AccentColor(red: 255, green: 0, blue: 255)),
        ("dourado", AccentColor(red: 255, green: 173, blue: 51))
    ]

    func testWithoutAnAccentEveryPaletteIsTheOriginalOne() {
        let states: [AssistantState] = [.idle, .thinking, .working, .waiting, .completed, .error, .inactive]
        for mascot in MascotKind.allCases {
            for state in states {
                let base = MascotPalette.palette(for: state, mascot: mascot)
                let same = MascotPalette.palette(for: state, mascot: mascot, accent: nil)
                XCTAssertEqual(
                    [base.core, base.ring, base.highlight, base.glow],
                    [same.core, same.ring, same.highlight, same.glow],
                    "\(mascot) \(state)"
                )
            }
        }
    }

    func testAccentOnlyReplacesTheBaseToneOfThinkingWorkingAndIdle() {
        let accent = AccentColor(red: 230, green: 40, blue: 160)
        for mascot in MascotKind.allCases {
            for state in [AssistantState.thinking, .working, .idle] {
                let base = MascotPalette.palette(for: state, mascot: mascot)
                let tinted = MascotPalette.palette(for: state, mascot: mascot, accent: accent)
                XCTAssertNotEqual(base.core, tinted.core, "\(mascot) \(state)")
                XCTAssertGreaterThan(tinted.core.red, tinted.core.green, "o matiz rosa deve aparecer")
            }
            for state in [AssistantState.waiting, .completed, .error, .inactive] {
                let base = MascotPalette.palette(for: state, mascot: mascot)
                let kept = MascotPalette.palette(for: state, mascot: mascot, accent: accent)
                XCTAssertEqual(
                    [base.core, base.ring, base.highlight, base.glow],
                    [kept.core, kept.ring, kept.highlight, kept.glow],
                    "\(mascot) \(state) mantém a cor semântica"
                )
            }
        }
    }

    func testEveryAccentStaysVisibleOnABlackBar() {
        for (name, accent) in Self.accents {
            let palette = AccentPalette.palette(for: accent)
            XCTAssertGreaterThanOrEqual(AccentPalette.luminance(palette.core), AccentPalette.coreLuminanceFloor, name)
            XCTAssertGreaterThanOrEqual(AccentPalette.luminance(palette.glow), AccentPalette.coreLuminanceFloor, name)
            XCTAssertGreaterThanOrEqual(AccentPalette.luminance(palette.ring), AccentPalette.ringLuminanceFloor, name)
            XCTAssertGreaterThanOrEqual(AccentPalette.luminance(palette.highlight), AccentPalette.highlightLuminanceFloor, name)
            XCTAssertGreaterThanOrEqual(AccentPalette.luminance(palette.highlight), AccentPalette.luminance(palette.core) - 0.0001, name)
        }
    }

    func testChromaticAccentsKeepTheirHueAndAreNotWashedOutToGrey() {
        let red = AccentPalette.palette(for: AccentColor(red: 255, green: 0, blue: 0)).core
        XCTAssertGreaterThan(red.red, red.green + 0.2)
        let green = AccentPalette.palette(for: AccentColor(red: 0, green: 255, blue: 0)).core
        XCTAssertGreaterThan(green.green, green.red + 0.2)
        let navy = AccentPalette.palette(for: AccentColor(red: 0, green: 0, blue: 90)).core
        XCTAssertGreaterThan(navy.blue, navy.red + 0.2)
        let nearGold = AccentPalette.palette(for: AccentColor(red: 255, green: 173, blue: 51)).core
        let jarvis = MascotPalette.palette(for: .thinking, mascot: .jarvis).core
        XCTAssertEqual(Double(nearGold.red), Double(jarvis.red), accuracy: 0.05)
        XCTAssertEqual(Double(nearGold.green), Double(jarvis.green), accuracy: 0.08)
    }

    func testBlackAndGreyTurnIntoLightNeutralInsteadOfDisappearing() {
        for accent in [AccentColor(red: 0, green: 0, blue: 0), AccentColor(red: 40, green: 40, blue: 40)] {
            let core = AccentPalette.palette(for: accent).core
            XCTAssertEqual(Double(core.red), Double(core.green), accuracy: 0.01)
            XCTAssertEqual(Double(core.green), Double(core.blue), accuracy: 0.01)
            XCTAssertGreaterThan(AccentPalette.luminance(core), 0.5)
        }
    }

    func testPaletteAndCGColorsAreCached() {
        let accent = AccentColor(red: 12, green: 200, blue: 150)
        let first = AccentPalette.palette(for: accent)
        let second = AccentPalette.palette(for: accent)
        XCTAssertEqual(first.core, second.core)
        XCTAssertTrue(first.core.cgColor(alpha: 0.5) === second.core.cgColor(alpha: 0.5))
        XCTAssertTrue(first.glow.cgColor() === second.glow.cgColor())
    }

    func testDifferentAccentsGiveDifferentPalettes() {
        let first = AccentPalette.palette(for: AccentColor(red: 255, green: 0, blue: 0))
        let second = AccentPalette.palette(for: AccentColor(red: 0, green: 255, blue: 0))
        XCTAssertNotEqual(first.core, second.core)
    }
}
