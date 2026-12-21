import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class SignalRenderTests: XCTestCase {
    private let frame = NSRect(x: 0, y: 0, width: 36, height: 30)

    override func setUpWithError() throws {
        try GraphicalSession.require()
    }

    func testSatellitesAppearAtTheirOrbitPositionsInAgentColors() throws {
        for mascot in MascotKind.allCases {
            let baseline = try render(mascot, state: .thinking, satellites: 0)
            let withSatellites = try render(mascot, state: .thinking, satellites: 3)
            let expected = MascotPalette.satellite(for: mascot).usingColorSpace(.deviceRGB)!

            for slot in 0..<3 {
                let point = orbitPoint(slot: slot)
                let without = try XCTUnwrap(baseline.colorAt(x: point.x, y: point.y)?.usingColorSpace(.deviceRGB))
                let with = try XCTUnwrap(withSatellites.colorAt(x: point.x, y: point.y)?.usingColorSpace(.deviceRGB))
                XCTAssertGreaterThan(RenderHelpers.distance(with, without), 0.2, "\(mascot) slot \(slot)")
                XCTAssertEqual(with.redComponent > with.blueComponent, expected.redComponent > expected.blueComponent, "\(mascot) slot \(slot)")
            }
            let hidden = orbitPoint(slot: 3)
            let untouched = try XCTUnwrap(withSatellites.colorAt(x: hidden.x, y: hidden.y)?.usingColorSpace(.deviceRGB))
            let reference = try XCTUnwrap(baseline.colorAt(x: hidden.x, y: hidden.y)?.usingColorSpace(.deviceRGB))
            XCTAssertEqual(RenderHelpers.distance(untouched, reference), 0, accuracy: 0.02)
        }
    }

    func testSatelliteCountIsCappedAtFourAndTheFourthBecomesBrighter() throws {
        let view = MascotKind.jarvis.makeHologramView()
        view.apply(subagentCount: 7)
        XCTAssertEqual(view.satelliteCount, 7)
        XCTAssertEqual(view.visibleSatelliteCount, SatelliteField.maximumVisible)
        view.apply(subagentCount: -3)
        XCTAssertEqual(view.satelliteCount, 0)

        let four = try render(.ultron, state: .thinking, satellites: 4)
        let five = try render(.ultron, state: .thinking, satellites: 5)
        let point = orbitPoint(slot: 3)
        let normal = try XCTUnwrap(four.colorAt(x: point.x, y: point.y)?.usingColorSpace(.deviceRGB))
        let bright = try XCTUnwrap(five.colorAt(x: point.x, y: point.y)?.usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(bright.redComponent, normal.redComponent)
    }

    func testStatusViewPropagatesSubagentCountOnlyForVisibleLanes() throws {
        let view = TouchBarStatusView()
        view.apply(lanes: [
            AgentLane(mascot: .jarvis, state: .working, subagentCount: 3),
            AgentLane(mascot: .ultron, state: .inactive, subagentCount: 2)
        ])
        XCTAssertEqual(view.hologram(for: .jarvis)?.satelliteCount, 3)
        XCTAssertEqual(view.hologram(for: .ultron)?.satelliteCount, 0)

        view.apply(lanes: [
            AgentLane(mascot: .jarvis, state: .completed, subagentCount: 0),
            AgentLane(mascot: .ultron, state: .working, subagentCount: 1)
        ])
        XCTAssertEqual(view.hologram(for: .jarvis)?.satelliteCount, 0)
        XCTAssertEqual(view.hologram(for: .ultron)?.satelliteCount, 1)
    }

    func testGlitchOverlayPeaksInRedAndAmber() throws {
        let effect = GlitchEffect()
        effect.layer.opacity = GlitchEffect.peakOpacity

        let rep = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 36, pixelsHigh: 30, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: rep))
        effect.layer.render(in: context.cgContext)

        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        for y in 0..<rep.pixelsHigh {
            for x in 0..<rep.pixelsWide {
                guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                red += color.redComponent * color.alphaComponent
                green += color.greenComponent * color.alphaComponent
                blue += color.blueComponent * color.alphaComponent
            }
        }
        XCTAssertGreaterThan(red, green)
        XCTAssertGreaterThan(green, blue)
        XCTAssertGreaterThan(red, 20)
    }

    func testGlitchPlaysOnlyInsideAWindowAndLeavesTheStateAlone() throws {
        let view = MascotKind.jarvis.makeHologramView()
        view.apply(state: .working)
        view.glitch()
        XCTAssertFalse(view.isGlitching)

        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: true)
        view.frame = frame
        window.contentView = view
        view.apply(state: .working)
        view.setPresented(true, animated: false)
        view.glitch()
        XCTAssertTrue(view.isGlitching)
    }

    func testGlitchIsIgnoredWhenNothingIsShowing() {
        let view = MascotKind.ultron.makeHologramView()
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: true)
        view.frame = frame
        window.contentView = view
        view.apply(state: .inactive)
        view.glitch()
        XCTAssertFalse(view.isGlitching)
    }

    func testUrgentWaitingGlowsProgressivelyStrongerAndKeepsTheWaitingHue() throws {
        for mascot in MascotKind.allCases {
            let calm = try renderWaiting(mascot, urgency: .calm)
            let attention = try renderWaiting(mascot, urgency: .attention)
            let urgent = try renderWaiting(mascot, urgency: .urgent)
            let firstStep = difference(calm, attention)
            XCTAssertGreaterThan(firstStep, 0, "\(mascot)")
            XCTAssertGreaterThan(difference(calm, urgent), firstStep, "\(mascot)")

            let average = RenderHelpers.averageColor(urgent)
            if mascot == .jarvis {
                XCTAssertGreaterThan(average.blue, average.red)
            } else if mascot == .ultron {
                XCTAssertGreaterThan(average.blue, average.green)
                XCTAssertGreaterThan(average.red, RenderHelpers.averageColor(calm).red - 0.01)
            }
        }
    }

    func testStatusViewPropagatesUrgencyToTheHologram() {
        let view = TouchBarStatusView()
        view.apply(lanes: [
            AgentLane(mascot: .jarvis, state: .waiting, urgency: .urgent),
            AgentLane(mascot: .ultron, state: .inactive)
        ])
        XCTAssertEqual(view.hologram(for: .jarvis)?.urgency, .urgent)
        view.apply(lanes: [
            AgentLane(mascot: .jarvis, state: .thinking, urgency: .urgent),
            AgentLane(mascot: .ultron, state: .inactive)
        ])
        XCTAssertEqual(view.hologram(for: .jarvis)?.urgency, .calm)
    }

    func testReducedMotionStopsTheOrbitButKeepsTheSatellites() throws {
        defer { MotionPolicy.forcesReducedMotion = false }
        MotionPolicy.forcesReducedMotion = true
        let view = MascotKind.jarvis.makeHologramView()
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: true)
        view.frame = frame
        window.contentView = view
        view.setPresented(true, animated: false)
        view.apply(state: .working)
        view.apply(subagentCount: 2)
        XCTAssertEqual(view.visibleSatelliteCount, 2)
        XCTAssertFalse(view.isOrbiting)

        MotionPolicy.forcesReducedMotion = false
        view.refreshMotion()
        XCTAssertTrue(view.isOrbiting)
    }

    private func render(_ mascot: MascotKind, state: AssistantState, satellites: Int) throws -> NSBitmapImageRep {
        let view = mascot.makeHologramView()
        view.frame = frame
        view.apply(state: state)
        view.apply(subagentCount: satellites)
        view.setPresented(true, animated: false)
        view.layoutSubtreeIfNeeded()
        return try RenderHelpers.bitmap(of: view)
    }

    private func renderWaiting(_ mascot: MascotKind, urgency: WaitUrgency) throws -> NSBitmapImageRep {
        let view = mascot.makeHologramView()
        view.frame = frame
        view.apply(state: .waiting, urgency: urgency)
        view.setPresented(true, animated: false)
        view.layoutSubtreeIfNeeded()
        return try RenderHelpers.bitmap(of: view)
    }

    private func difference(_ lhs: NSBitmapImageRep, _ rhs: NSBitmapImageRep) -> CGFloat {
        var total: CGFloat = 0
        for y in 0..<lhs.pixelsHigh {
            for x in 0..<lhs.pixelsWide {
                guard let first = lhs.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                      let second = rhs.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                total += RenderHelpers.distance(first, second)
            }
        }
        return total
    }

    private func orbitPoint(slot: Int, pixelScale: CGFloat = 2) -> (x: Int, y: Int) {
        let angle = SatelliteField.startAngle(slot: slot)
        let radius: CGFloat = 13.9
        let x = frame.midX + cos(angle) * radius
        let yUp = frame.midY + sin(angle) * radius
        return (Int((x * pixelScale).rounded()), Int(((frame.height - yUp) * pixelScale).rounded()))
    }
}
