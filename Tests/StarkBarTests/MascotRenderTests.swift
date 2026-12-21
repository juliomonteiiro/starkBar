import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class MascotRenderTests: XCTestCase {
    private typealias Average = RenderHelpers.Average

    override func setUpWithError() throws {
        try GraphicalSession.require()
    }

    func testHologramsRenderDistinctPalettesPerAgentAndState() throws {
        var averages: [String: Average] = [:]
        for mascot in MascotKind.allCases {
            for state in [AssistantState.thinking, .waiting, .completed, .error] {
                let view = mascot.makeHologramView()
                view.frame = NSRect(x: 0, y: 0, width: 36, height: 30)
                view.apply(state: state)
                view.setPresented(true, animated: false)
                view.layoutSubtreeIfNeeded()

                averages["\(mascot.rawValue)-\(state.rawValue)"] = RenderHelpers.averageColor(try RenderHelpers.bitmap(of: view))
            }
        }

        let jarvisThinking = try XCTUnwrap(averages["jarvis-thinking"])
        let ultronThinking = try XCTUnwrap(averages["ultron-thinking"])
        XCTAssertGreaterThan(jarvisThinking.red, jarvisThinking.blue)
        XCTAssertGreaterThan(ultronThinking.blue, ultronThinking.red)

        for mascot in MascotKind.allCases {
            let completed = try XCTUnwrap(averages["\(mascot.rawValue)-completed"])
            let error = try XCTUnwrap(averages["\(mascot.rawValue)-error"])
            XCTAssertGreaterThan(completed.green, completed.red)
            XCTAssertGreaterThan(error.red, error.green)
        }

        let jarvisWaiting = try XCTUnwrap(averages["jarvis-waiting"])
        XCTAssertGreaterThan(jarvisWaiting.blue, jarvisWaiting.red)
        let ultronWaiting = try XCTUnwrap(averages["ultron-waiting"])
        XCTAssertGreaterThan(ultronWaiting.red, ultronThinking.red)
    }

    func testStatusViewPresentsOnlyVisibleLanesFromTheLeft() throws {
        let view = TouchBarStatusView()
        view.apply(appearance: .hidingIdleAgents, reducesMotion: true)
        view.apply(lanes: [
            AgentLane(mascot: .jarvis, state: .idle),
            AgentLane(mascot: .ultron, state: .working)
        ])
        view.layoutSubtreeIfNeeded()

        XCTAssertEqual(view.presentedMascots, [.ultron])
        let holograms = view.subviews.compactMap { $0 as? HologramView }
        XCTAssertEqual(holograms.first(where: { $0.mascot == .ultron })?.frame.minX, 2)

        view.apply(lanes: MascotKind.allCases.map { AgentLane(mascot: $0, state: $0 == .jarvis || $0 == .ultron ? .thinking : .inactive) })
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(view.presentedMascots, [.jarvis, .ultron])
        let jarvis = try XCTUnwrap(holograms.first(where: { $0.mascot == .jarvis }))
        let ultron = try XCTUnwrap(holograms.first(where: { $0.mascot == .ultron }))
        XCTAssertLessThan(jarvis.frame.maxX, ultron.frame.minX)
    }
}
