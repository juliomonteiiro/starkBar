import AppKit
import XCTest
@testable import StarkBarCore

private enum ColorMath {
    static func linear(_ value: CGFloat) -> Double {
        let channel = Double(value)
        return channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }

    static func luminance(_ color: PaletteColor) -> Double {
        0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
    }

    static func contrast(_ first: PaletteColor, _ second: PaletteColor) -> Double {
        let high = max(luminance(first), luminance(second))
        let low = min(luminance(first), luminance(second))
        return (high + 0.05) / (low + 0.05)
    }

    static let black = PaletteColor(0, 0, 0)
    static let white = PaletteColor(1, 1, 1)

    static func oklab(_ color: PaletteColor) -> (l: Double, a: Double, b: Double) {
        let red = linear(color.red)
        let green = linear(color.green)
        let blue = linear(color.blue)
        let long = cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue)
        let medium = cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue)
        let short = cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue)
        return (
            0.2104542553 * long + 0.7936177850 * medium - 0.0040720468 * short,
            1.9779984951 * long - 2.4285922050 * medium + 0.4505937099 * short,
            0.0259040371 * long + 0.7827717662 * medium - 0.8086757660 * short
        )
    }

    static func distance(_ first: PaletteColor, _ second: PaletteColor) -> Double {
        let left = oklab(first)
        let right = oklab(second)
        let dl = left.l - right.l
        let da = left.a - right.a
        let db = left.b - right.b
        return (dl * dl + da * da + db * db).squareRoot()
    }
}

@MainActor
final class HologramRigsTests: XCTestCase {
    private let newcomers = MascotKind.introducedInSchemaVersion4
    private let everyState: [AssistantState] = [.idle, .thinking, .working, .waiting, .completed, .error, .inactive]

    func testEveryAgentHasItsOwnRigWithUniqueLayerNames() {
        var seen: [Set<String>] = []
        for mascot in MascotKind.allCases {
            let rig = MascotRigs.rig(for: mascot)
            XCTAssertEqual(rig.mascot, mascot)
            let names = rig.layers.map(\.name)
            XCTAssertEqual(Set(names).count, names.count, "\(mascot)")
            XCTAssertGreaterThanOrEqual(names.count, 4, "\(mascot)")
            seen.append(Set(names))
        }
        for (index, names) in seen.enumerated() {
            for other in seen[(index + 1)...] {
                XCTAssertNotEqual(names, other)
            }
        }
    }

    func testNewRigsDifferFromEachOtherInGeometry() {
        var signatures: [String: MascotKind] = [:]
        for mascot in MascotKind.allCases {
            let rig = MascotRigs.rig(for: mascot)
            let signature = rig.layers.map { spec in
                let box = spec.path.boundingBoxOfPath
                return String(format: "%.2f,%.2f,%.2f,%.2f", box.minX, box.minY, box.width, box.height)
            }.joined(separator: "|")
            XCTAssertNil(signatures[signature], "\(mascot) repete a geometria de \(String(describing: signatures[signature]))")
            signatures[signature] = mascot
        }
    }

    func testNewRigsStayInsideTheThirtyPointGrid() {
        for mascot in newcomers {
            let rig = MascotRigs.rig(for: mascot)
            for spec in rig.layers {
                let box = spec.path.boundingBoxOfPath.insetBy(dx: -spec.lineWidth / 2, dy: -spec.lineWidth / 2)
                XCTAssertTrue(HologramMetrics.gridBounds.insetBy(dx: 0.4, dy: 0.4).contains(box), "\(mascot) \(spec.name) \(box)")
                XCTAssertGreaterThan(spec.alpha, 0.3, "\(mascot) \(spec.name)")
            }
            XCTAssertLessThan(rig.scanRadius, rig.ringRadius)
            XCTAssertLessThan(rig.ringRadius, HologramMetrics.satelliteOrbitRadius - HologramMetrics.satelliteDotRadius)
        }
    }

    func testNewRigsSpinPartsInBothDirections() {
        for mascot in newcomers {
            let spins = MascotRigs.rig(for: mascot).layers.compactMap(\.spin).filter { $0.clock != .still }
            XCTAssertTrue(spins.contains { $0.clockwise }, "\(mascot)")
            XCTAssertTrue(spins.contains { !$0.clockwise }, "\(mascot)")
        }
    }

    func testRotationNeverFallsBelowTheMinimumDurationInAnyState() {
        for mascot in newcomers {
            for state in everyState {
                for urgency in WaitUrgency.allCases {
                    let profile = MascotAnimationProfile.profile(for: state, urgency: urgency, reduceMotion: false)
                    guard let rotation = profile.rotation else {
                        continue
                    }
                    for spec in MascotRigs.rig(for: mascot).layers {
                        guard let spin = spec.spin else {
                            continue
                        }
                        let base: CFTimeInterval
                        switch spin.clock {
                        case .outer: base = rotation.outer
                        case .inner: base = rotation.inner
                        case .particle: base = rotation.particle
                        case .still: continue
                        }
                        XCTAssertGreaterThanOrEqual(base * spin.speedMultiplier, HologramTiming.minimumRotationDuration, "\(mascot) \(spec.name) \(state)")
                    }
                }
            }
        }
    }

    func testOnlyVisionCarriesTheWarmMindStoneAndOnlyUltronMorphs() {
        for mascot in MascotKind.allCases {
            let layers = MascotRigs.rig(for: mascot).layers
            XCTAssertEqual(layers.contains { $0.tint == .mindStone }, mascot == .vision, "\(mascot)")
            let morphs = layers.contains { spec in
                if case .morph = spec.decoration {
                    return true
                }
                return false
            }
            XCTAssertEqual(morphs, mascot == .ultron, "\(mascot)")
        }
        XCTAssertGreaterThan(ColorMath.distance(MascotPalette.mindStone, AgentPalette.vision.active.core), 0.2)
    }

    func testActiveColorsOfTheFiveAgentsAreFarApart() {
        let palettes = MascotKind.allCases.map { AgentCatalog.definition(for: $0).palette }
        let roles: [(String, (AgentPalette) -> PaletteColor)] = [
            ("core", { $0.active.core }),
            ("highlight", { $0.active.highlight }),
            ("glow", { $0.active.glow })
        ]
        for (name, role) in roles {
            for (index, first) in palettes.enumerated() {
                for (offset, second) in palettes[(index + 1)...].enumerated() {
                    let other = MascotKind.allCases[index + 1 + offset]
                    XCTAssertGreaterThan(ColorMath.distance(role(first), role(second)), name == "highlight" ? 0.05 : 0.1, "\(name) \(MascotKind.allCases[index]) \(other)")
                }
            }
        }
    }

    func testWaitingAndSatelliteColorsOfTheFiveAgentsAreFarApart() {
        let palettes = MascotKind.allCases.map { AgentCatalog.definition(for: $0).palette }
        for (index, first) in palettes.enumerated() {
            for (offset, second) in palettes[(index + 1)...].enumerated() {
                let pair = "\(MascotKind.allCases[index]) \(MascotKind.allCases[index + 1 + offset])"
                XCTAssertGreaterThan(ColorMath.distance(first.waiting.core, second.waiting.core), 0.1, "waiting \(pair)")
                XCTAssertGreaterThan(ColorMath.distance(first.satellite, second.satellite), 0.06, "satellite \(pair)")
            }
        }
    }

    func testNewAgentsKeepAwayFromTheSemanticStateColors() {
        let semantic = [MascotPalette.palette(for: .completed, mascot: .jarvis), MascotPalette.palette(for: .error, mascot: .jarvis)]
        for mascot in newcomers {
            let palette = AgentCatalog.definition(for: mascot).palette
            for state in [palette.active, palette.waiting] {
                for reserved in semantic {
                    XCTAssertGreaterThan(ColorMath.distance(state.core, reserved.core), 0.1, "\(mascot)")
                }
            }
        }
    }

    func testNewPalettesAreLegibleOnTheDarkBarAndTheirSatelliteOnBothAppearances() {
        for mascot in newcomers {
            let palette = AgentCatalog.definition(for: mascot).palette
            for set in [palette.active, palette.waiting] {
                XCTAssertGreaterThanOrEqual(ColorMath.contrast(set.core, ColorMath.black), 6, "\(mascot) core")
                XCTAssertGreaterThanOrEqual(ColorMath.contrast(set.highlight, ColorMath.black), 10, "\(mascot) highlight")
                XCTAssertGreaterThanOrEqual(ColorMath.contrast(set.glow, ColorMath.black), 5, "\(mascot) glow")
                XCTAssertGreaterThanOrEqual(ColorMath.contrast(set.ring, ColorMath.black), 3, "\(mascot) ring")
                XCTAssertGreaterThan(ColorMath.luminance(set.highlight), ColorMath.luminance(set.core), "\(mascot)")
            }
            XCTAssertGreaterThanOrEqual(ColorMath.contrast(palette.satellite, ColorMath.black), 4.5, "\(mascot)")
            XCTAssertGreaterThanOrEqual(ColorMath.contrast(palette.satellite, ColorMath.white), 2, "\(mascot)")
        }
    }

    func testEveryStateResolvesAPaletteAndAProfileForEveryAgent() {
        for mascot in MascotKind.allCases {
            for state in everyState {
                let palette = MascotPalette.palette(for: state, mascot: mascot)
                XCTAssertGreaterThan(ColorMath.contrast(palette.core, ColorMath.black), 3, "\(mascot) \(state)")
                let profile = MascotAnimationProfile.profile(for: state, reduceMotion: false)
                XCTAssertGreaterThan(profile.glowOpacity, 0)
            }
        }
    }

    func testStateColorsStayRecognizableOnTheNewAgents() {
        for mascot in newcomers {
            let completed = MascotPalette.palette(for: .completed, mascot: mascot).core
            let error = MascotPalette.palette(for: .error, mascot: mascot).core
            let active = MascotPalette.palette(for: .working, mascot: mascot).core
            let waiting = MascotPalette.palette(for: .waiting, mascot: mascot).core
            let states = [completed, error, active, waiting]
            for (index, first) in states.enumerated() {
                for second in states[(index + 1)...] {
                    XCTAssertGreaterThan(ColorMath.distance(first, second), 0.08, "\(mascot)")
                }
            }
        }
    }

    func testRendersEveryNewAgentInEveryStateWithVisibleContentAndDistinctLooks() throws {
        try GraphicalSession.require()
        for mascot in newcomers {
            var renders: [AssistantState: NSBitmapImageRep] = [:]
            for state in everyState {
                let view = mascot.makeHologramView()
                view.frame = NSRect(x: 0, y: 0, width: 36, height: 30)
                view.apply(state: state)
                view.setPresented(true, animated: false)
                view.layoutSubtreeIfNeeded()
                let rep = try RenderHelpers.bitmap(of: view)
                XCTAssertTrue(RenderHelpers.hasVisibleContrast(rep, minimumSpread: 0.05), "\(mascot) \(state)")
                renders[state] = rep
            }
            for (first, second) in [(AssistantState.thinking, AssistantState.waiting), (.thinking, .completed), (.thinking, .error), (.waiting, .error)] {
                let left = RenderHelpers.averageColor(try XCTUnwrap(renders[first]))
                let right = RenderHelpers.averageColor(try XCTUnwrap(renders[second]))
                let spread = abs(left.red - right.red) + abs(left.green - right.green) + abs(left.blue - right.blue)
                XCTAssertGreaterThan(spread, 0.004, "\(mascot) \(first) \(second)")
            }
        }
    }
}
