import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class DisplayNameWiringTests: XCTestCase {
    private func preferences(jarvis: String? = nil, ultron: String? = nil) -> StarkBarPreferences {
        var preferences = StarkBarPreferences()
        if let jarvis {
            preferences[agent: .jarvis].displayName = jarvis
        }
        if let ultron {
            preferences[agent: .ultron].displayName = ultron
        }
        return preferences
    }

    func testAgentNamesFallBackToTheBuiltInNames() {
        XCTAssertEqual(AgentNames.standard.name(for: .jarvis), MascotKind.jarvis.displayName)
        XCTAssertEqual(AgentNames(preferences: preferences(jarvis: "")).name(for: .jarvis), MascotKind.jarvis.displayName)
        XCTAssertEqual(AgentNames(preferences: preferences(jarvis: "Claude")).name(for: .jarvis), "Claude")
        XCTAssertEqual(
            AgentNames(preferences: preferences(jarvis: "Claude", ultron: "Cursor")).joined(separator: " + ", order: [.ultron, .jarvis]),
            "Cursor + Claude"
        )
    }

    func testDiagnosticsStatusTextUsesTheConfiguredNames() {
        let lanes = [AgentLane(mascot: .jarvis, state: .working), AgentLane(mascot: .ultron, state: .inactive)]
        let names = AgentNames(preferences: preferences(jarvis: "Claude"))
        XCTAssertTrue(DiagnosticsFormat.activitySummary(lanes: lanes, names: names).hasPrefix("Claude · "))
        XCTAssertTrue(DiagnosticsFormat.activitySummary(lanes: lanes).hasPrefix("JARVIS · "))
    }

    func testStatusItemShowsNamesAndStatusWithoutRebuildingTheMenu() throws {
        let controller = StatusItemController(actions: .init(
            showPreferences: {}, showOnTouchBar: {}, showDiagnostics: {}, runDemo: {}, quit: {}
        ))
        let menu = controller.makeMenu()
        let demo = try XCTUnwrap(menu.items.first { $0.title == controller.demoTitle })
        XCTAssertEqual(controller.toolTip, Strings.Menu.statusItemToolTip)

        let appearance = TouchBarAppearance(preferences: preferences(jarvis: "Claude", ultron: "Cursor"))
        controller.update(appearance: appearance, lanes: [
            AgentLane(mascot: .jarvis, state: .thinking), AgentLane(mascot: .ultron, state: .inactive)
        ])
        XCTAssertEqual(demo.title, Strings.Menu.demo)
        XCTAssertEqual(controller.demoTitle, demo.title)
        XCTAssertEqual(controller.toolTip, Strings.Menu.toolTip(status: "Claude: Pensando"))

        var swapped = preferences(jarvis: "Claude", ultron: "Cursor")
        swapped.appearance.agentOrder = [.ultron, .jarvis]
        controller.update(appearance: TouchBarAppearance(preferences: swapped), lanes: [
            AgentLane(mascot: .jarvis, state: .waiting), AgentLane(mascot: .ultron, state: .working)
        ])
        XCTAssertEqual(demo.title, Strings.Menu.demo)
        XCTAssertEqual(controller.toolTip, Strings.Menu.toolTip(status: "Cursor: Trabalhando · Claude: Esperando você"))

        controller.update(appearance: .standard, lanes: AgentLane.allInactive)
        XCTAssertEqual(controller.toolTip, Strings.Menu.statusItemToolTip)
        XCTAssertEqual(demo.title, Strings.Menu.demo)
    }

    func testPreviewCellAppliesGlowAccentAndScaleFromPreferences() throws {
        try GraphicalSession.require()
        let cell = PreviewAgentCell(mascot: .ultron, baseSide: 76, slotSide: 84)
        let accent = AccentColor(red: 20, green: 200, blue: 90)
        var preferences = StarkBarPreferences()
        preferences[agent: .ultron].accentColor = accent
        preferences.appearance.glowIntensity = 0.5
        preferences.appearance.hologramScale = 0.8
        cell.apply(preferences: preferences, scenario: .working)
        XCTAssertEqual(cell.hologram.style, HologramStyle(glowIntensity: 0.5, accent: accent))
        XCTAssertEqual(cell.hologramSide, 76 * 0.8, accuracy: 0.001)

        cell.apply(preferences: .standard, scenario: .working)
        XCTAssertEqual(cell.hologram.style, .standard)
        XCTAssertEqual(cell.hologramSide, 76, accuracy: 0.001)
    }

    func testRecoveryWatcherConfigureKeepsTheRequestToRun() {
        let bridge = FakeGlobalBridge()
        let watcher = RecoveryWatcher(bridge: bridge, interval: 3, hasVisibleLanes: { true })
        defer { watcher.stop() }
        XCTAssertFalse(watcher.isRunning)
        watcher.start()
        XCTAssertTrue(watcher.isRunning)
        watcher.configure(interval: nil)
        XCTAssertFalse(watcher.isRunning)
        XCTAssertFalse(watcher.isEnabled)
        watcher.configure(interval: 8)
        XCTAssertTrue(watcher.isRunning, "religar retoma o timer que alguém ainda queria")
        XCTAssertEqual(watcher.interval, 8)
        watcher.stop()
        watcher.configure(interval: 5)
        XCTAssertFalse(watcher.isRunning, "sem pedido de execução o timer não nasce")
    }
}
