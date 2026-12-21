import AppKit
import XCTest
@testable import StarkBarCore

final class FiveAgentsMigrationTests: XCTestCase {
    private let novos = MascotKind.introducedInSchemaVersion4

    private func decode(_ json: String) throws -> StarkBarPreferences {
        try JSONDecoder().decode(StarkBarPreferences.self, from: Data(json.utf8))
    }

    func testSchemaThreeWithTwoAgentsEnablesTheNewOnesAtTheEndOfTheOrder() throws {
        let decoded = try decode(#"{"schemaVersion":3,"enabledMascots":["jarvis","ultron"],"appearance":{"agentOrder":["ultron","jarvis"]}}"#)
        XCTAssertEqual(decoded.enabledMascots, Set(MascotKind.allCases))
        XCTAssertEqual(decoded.appearance.agentOrder, [.ultron, .jarvis] + novos)
        XCTAssertEqual(decoded.sanitized().schemaVersion, StarkBarPreferences.currentSchemaVersion)
    }

    func testSchemaThreeKeepsAnAgentSwitchedOffAndEnablesOnlyTheNewOnes() throws {
        let decoded = try decode(#"{"schemaVersion":3,"enabledMascots":["jarvis"]}"#)
        XCTAssertEqual(decoded.enabledMascots, Set([MascotKind.jarvis] + novos))
        XCTAssertFalse(decoded.isEnabled(.ultron))
    }

    func testSchemaFourRespectsWhatWasStoredIncludingNewAgentsSwitchedOff() throws {
        let decoded = try decode(#"{"schemaVersion":4,"enabledMascots":["jarvis","friday"],"appearance":{"agentOrder":["vision","jarvis"]}}"#)
        XCTAssertEqual(decoded.enabledMascots, [.jarvis, .friday])
        XCTAssertEqual(decoded.appearance.agentOrder, [.vision, .jarvis, .ultron, .friday, .edith])
    }

    func testUnknownAgentsAreIgnoredAndOrderIsAlwaysAPermutationOfFive() throws {
        let decoded = try decode(#"{"schemaVersion":4,"enabledMascots":["hal","edith"],"agents":{"hal":{"displayName":"X"},"edith":{"displayName":"E"}},"appearance":{"agentOrder":["hal","edith","edith","jarvis"]}}"#)
        XCTAssertEqual(decoded.enabledMascots, [.edith])
        XCTAssertEqual(decoded[agent: .edith].displayName, "E")
        XCTAssertEqual(decoded.appearance.agentOrder, [.edith, .jarvis, .ultron, .friday, .vision])
        XCTAssertEqual(Set(decoded.agents.keys), Set(MascotKind.allCases))
    }

    func testStoreMigratesSchemaThreeAndSavesSchemaFour() throws {
        let defaults = TestDefaults.make(for: self)
        defaults.set(Data(#"{"schemaVersion":3,"hasCompletedOnboarding":true,"enabledMascots":["jarvis","ultron"]}"#.utf8), forKey: PreferencesStore.storageKey)
        let store = PreferencesStore(defaults: defaults)
        let loaded = store.load()
        XCTAssertEqual(loaded.enabledMascots, Set(MascotKind.allCases))
        XCTAssertTrue(loaded.hasCompletedOnboarding)
        store.save(loaded)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(defaults.data(forKey: PreferencesStore.storageKey))) as? [String: Any])
        XCTAssertEqual(object["schemaVersion"] as? Int, StarkBarPreferences.currentSchemaVersion)
        XCTAssertEqual(Set(try XCTUnwrap(object["enabledMascots"] as? [String])), Set(MascotKind.allCases.map(\.rawValue)))
    }

    func testExportAndImportRoundTripWithFiveAgents() throws {
        var preferences = StarkBarPreferences()
        preferences.appearance.agentOrder = [.vision, .edith, .friday, .ultron, .jarvis]
        preferences.setEnabled(.edith, false)
        preferences[agent: .vision] = AgentPreferences(displayName: "Visão", accentColor: AccentColor(hex: "#11AA88"))
        let data = try PreferencesArchive.encode(preferences, exportedAt: Date(timeIntervalSince1970: 1_800_000_000))
        let imported = try PreferencesArchive.decode(data)
        XCTAssertEqual(imported, preferences)
        XCTAssertEqual(imported.appearance.agentOrder, [.vision, .edith, .friday, .ultron, .jarvis])
        XCTAssertFalse(imported.isEnabled(.edith))
    }

    func testImportingAnOldArchiveEnablesTheNewAgents() throws {
        let json = #"{"exportedBy":"Stark Bar","exportedAt":"2027-01-15T08:00:00Z","schemaVersion":3,"preferences":{"schemaVersion":3,"enabledMascots":["ultron"]}}"#
        let imported = try PreferencesArchive.decode(Data(json.utf8))
        XCTAssertEqual(imported.enabledMascots, Set([MascotKind.ultron] + novos))
    }

    func testFutureSchemaIsStillRejectedByTheArchive() {
        let json = #"{"exportedBy":"Stark Bar","exportedAt":"2027-01-15T08:00:00Z","schemaVersion":\#(StarkBarPreferences.currentSchemaVersion + 1),"preferences":{}}"#
        XCTAssertThrowsError(try PreferencesArchive.decode(Data(json.utf8)))
    }
}

final class FiveAgentsSessionTests: XCTestCase {
    func testEachSourceDrivesItsOwnLane() {
        let manager = SessionManager()
        let start = EventFactory.epoch
        var snapshot = manager.applying(EventFactory.make(.toolStarted, at: start, session: "a", source: .claudeCode))
        for (index, source) in [AgentSource.codex, .gemini, .copilot].enumerated() {
            snapshot = manager.applying(EventFactory.make(.promptSubmitted, at: start.addingTimeInterval(Double(index + 1)), session: "s\(index)", source: source))
        }
        XCTAssertEqual(snapshot.lanes.map(\.mascot), MascotKind.allCases)
        let states = Dictionary(uniqueKeysWithValues: snapshot.lanes.map { ($0.mascot, $0.state) })
        XCTAssertEqual(states[.jarvis], .working)
        XCTAssertEqual(states[.ultron], .inactive)
        XCTAssertEqual(states[.friday], .thinking)
        XCTAssertEqual(states[.edith], .thinking)
        XCTAssertEqual(states[.vision], .thinking)
    }
}

final class DemoScriptFiveAgentsTests: XCTestCase {
    func testLegacyScriptIsUnchangedForJarvisAndUltron() {
        XCTAssertEqual(DemoScript.steps, DemoScript.steps(for: [.jarvis, .ultron]))
        XCTAssertEqual(Set(DemoScript.steps.map(\.mascot)), [.jarvis, .ultron])
        XCTAssertEqual(DemoScript.steps.count, DemoScript.legacySteps.count)
        XCTAssertEqual(DemoScript.steps.map(\.delay), DemoScript.steps.map(\.delay).sorted())
    }

    func testEveryEnabledAgentIsDemonstrated() {
        let steps = DemoScript.steps(for: MascotKind.allCases)
        XCTAssertEqual(Set(steps.map(\.mascot)), Set(MascotKind.allCases))
        XCTAssertEqual(steps.map(\.delay), steps.map(\.delay).sorted())
        let perAgent = Dictionary(grouping: steps, by: \.mascot).mapValues(\.count)
        XCTAssertEqual(perAgent[.friday], perAgent[.ultron])
        XCTAssertEqual(Set(steps.flatMap { DemoScript.events(for: $0).map(\.source) }), Set(AgentSource.allCases.filter(\.isAgent)))
    }

    func testOnlyEnabledAgentsAppear() {
        XCTAssertEqual(Set(DemoScript.steps(for: [.edith]).map(\.mascot)), [.edith])
        XCTAssertEqual(Set(DemoScript.steps(for: [.jarvis, .vision]).map(\.mascot)), [.jarvis, .vision])
        XCTAssertTrue(DemoScript.steps(for: []).isEmpty)
    }
}

@MainActor
final class FiveAgentsUITests: XCTestCase {
    override func setUpWithError() throws {
        try GraphicalSession.require()
    }

    func testPreviewStripShowsFiveCellsInTheStoredOrder() {
        let strip = HologramPreviewStrip(scenarios: PreviewScenarioStore())
        var preferences = StarkBarPreferences()
        preferences.appearance.agentOrder = [.vision, .edith, .friday, .ultron, .jarvis]
        strip.apply(preferences)
        XCTAssertEqual(strip.displayedOrder, [.vision, .edith, .friday, .ultron, .jarvis])
        XCTAssertEqual(strip.cells.count, 5)
    }

    func testSimulatorOffersEveryAgentPlusAll() {
        let simulator = DiagnosticsSimulatorView()
        XCTAssertEqual(simulator.targetControl.segmentCount, MascotKind.allCases.count + 1)
        XCTAssertNil(simulator.selectedMascot)
        simulator.targetControl.selectedSegment = 3
        XCTAssertEqual(simulator.selectedMascot, .edith)
    }

    func testOnboardingModelKeepsFiveRowsAndMarksPendingOnesUnavailable() throws {
        let environment = try FakeOnboardingEnvironment.make(for: self)
        let model = OnboardingViewModel(environment: environment, loginItem: FakeLoginItem())
        XCTAssertEqual(model.hookRows.map(\.target), AgentCatalog.hookSources)
        XCTAssertEqual(model.hookRows.filter(\.isAvailable).map(\.target), AgentCatalog.installableSources)
        for row in model.hookRows where !row.isAvailable {
            XCTAssertEqual(row.badge, Strings.Agents.unavailable)
            XCTAssertEqual(row.level, .neutral)
        }
        XCTAssertEqual(model.hooksHealth, .notInstalled)
    }

    func testHooksPaneListsFiveAgentsAndDisablesOnlyThePendingOnes() throws {
        let delegate = PreferencesTestDelegate()
        let pane = HooksPreferencesViewController(host: delegate, previewScenarios: PreviewScenarioStore())
        _ = pane.view
        pane.reloadContent()
        for source in AgentCatalog.hookSources {
            XCTAssertNotNil(pane.badge(for: source), "\(source)")
        }
        for definition in AgentCatalog.agents {
            let source = definition.source
            if definition.adapter.isImplemented {
                XCTAssertNotEqual(pane.badge(for: source)?.text, Strings.Agents.unavailable, "\(source)")
                XCTAssertEqual(pane.buttons(for: source)?.install.isEnabled, true, "\(source)")
            } else {
                XCTAssertEqual(pane.badge(for: source)?.text, Strings.Agents.unavailable, "\(source)")
                XCTAssertEqual(pane.buttons(for: source)?.install.isEnabled, false, "\(source)")
            }
        }
    }

    func testDiagnosticsHooksCardListsEveryAgent() {
        let content = DiagnosticsFactory.content()
        let card = content.viewModel.cards.first { $0.id == .hooks }
        let ids = card?.rows.map(\.id) ?? []
        for source in AgentCatalog.hookSources {
            XCTAssertTrue(ids.contains(DiagnosticsViewModel.RowID.hooks(for: source)), "\(source)")
        }
        XCTAssertTrue(ids.contains(DiagnosticsViewModel.RowID.claudeFile))
        for definition in AgentCatalog.agents where !definition.adapter.isImplemented {
            XCTAssertFalse(ids.contains(DiagnosticsViewModel.RowID.configurationFile(for: definition.source)), "\(definition.source)")
        }
    }
}
