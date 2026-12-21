import AppKit
import XCTest
@testable import StarkBarCore

private final class ProbeCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0

    func increment() {
        lock.lock()
        value += 1
        lock.unlock()
    }

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

@MainActor
final class DiagnosticsPresenterTests: XCTestCase {
    private struct Harness {
        let presenter: DiagnosticsPresenter
        let fixture: CoordinatorFixture
        let pasteboard: NSPasteboard
        let probes: ProbeCounter
        let informed: Box<[(String, String)]>
        let suggestedNames: Box<[String]>
        let destination: Box<URL?>
    }

    @MainActor
    final class Box<Value> {
        var value: Value
        init(_ value: Value) {
            self.value = value
        }
    }

    override func setUpWithError() throws {
        try GraphicalSession.require()
    }

    private func makeHarness(confirmHooks: Bool = false, now: Date = EventFactory.epoch) throws -> Harness {
        let fixture = try CoordinatorFixture.make(for: self)
        let home = fixture.home
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("starkbar-test-\(UUID().uuidString)"))
        addTeardownBlock { pasteboard.releaseGlobally() }
        let hookActions = HookActionsPresenter(manager: { TempHome.makeManager(home: home) }, confirm: { _, _, _ in confirmHooks })
        let probes = ProbeCounter()
        let informed = Box<[(String, String)]>([])
        let names = Box<[String]>([])
        let destination = Box<URL?>(nil)
        let presenter = DiagnosticsPresenter(
            coordinator: fixture.coordinator,
            hookActions: hookActions,
            pasteboard: pasteboard,
            chooseSaveDestination: { name in
                names.value.append(name)
                return destination.value
            },
            inform: { informed.value.append(($0, $1)) },
            now: { now },
            probeSystem: { previous in
                probes.increment()
                return Self.healthyProbe(previous: previous)
            }
        )
        return Harness(
            presenter: presenter, fixture: fixture, pasteboard: pasteboard, probes: probes,
            informed: informed, suggestedNames: names, destination: destination
        )
    }

    private nonisolated static func healthyProbe(previous: DiagnosticsPresenter.SystemProbe?) -> DiagnosticsPresenter.SystemProbe {
        DiagnosticsPresenter.SystemProbe(
            environment: EnvironmentSnapshot(
                architecture: "x86_64", modelIdentifier: "MacBookPro15,2", processorName: "Intel Core i7",
                memoryBytes: 16 * 1_073_741_824, macOSVersion: "14.8", macOSBuild: "23J1", sipEnabled: true, processIdentifiers: [:]
            ),
            touchBar: TouchBarSystemProbe(
                hardwarePresent: true, touchBarServerRunning: true, controlStripRunning: true,
                publicAPIAvailable: true, presentationMode: .appWithControlStrip
            ),
            privateAPI: PrivateAPIProbeResult(
                frameworkPath: "/x", frameworkLoadable: true, loadError: nil,
                appKitSelectors: PrivateTouchBarSelectors.probed.map { PrivateSelectorProbe(name: $0, present: true) }
            ),
            collectedAt: Date()
        )
    }

    private func presentedContent(_ harness: Harness) async throws -> (DiagnosticWindowController, DiagnosticsContent) {
        let controller = harness.presenter.makeWindowController()
        let content = await harness.presenter.collect()
        controller.update(content)
        return (controller, content)
    }

    func testCollectBuildsTheViewModelAndTheReportFromOneInputWithoutShellingOut() async throws {
        let harness = try makeHarness()
        harness.fixture.coordinator.apply(EventFactory.make(.toolStarted, session: "0123456789abcdef", tool: "Bash"))
        let content = await harness.presenter.collect()

        XCTAssertEqual(harness.probes.count, 1)
        XCTAssertEqual(content.viewModel.row(DiagnosticsViewModel.RowID.hardware)?.status, .ok)
        XCTAssertEqual(content.events.count, 1)
        XCTAssertTrue(content.report.contains(content.viewModel.banner.headline))
        XCTAssertFalse(content.report.contains(NSHomeDirectory()))
        XCTAssertFalse(content.report.contains("0123456789abcdef"))
        XCTAssertTrue(content.report.contains("0123…cdef"))
    }

    func testTheSystemProbeIsReusedForRapidRefreshes() async throws {
        let harness = try makeHarness()
        _ = await harness.presenter.collect()
        _ = await harness.presenter.collect()
        XCTAssertEqual(harness.probes.count, 1)
    }

    func testCopyPutsExactlyTheReportOnThePasteboardAndConfirms() async throws {
        let harness = try makeHarness()
        let (controller, content) = try await presentedContent(harness)
        harness.presenter.diagnosticWindowDidRequestCopyReport()

        XCTAssertEqual(harness.pasteboard.string(forType: .string), content.report)
        XCTAssertEqual(controller.contentController.actionBar.feedbackText, Strings.Diagnostics.reportCopied)
    }

    func testCopyAndSaveDoNothingBeforeTheFirstCollection() throws {
        let harness = try makeHarness()
        _ = harness.presenter.makeWindowController()
        harness.presenter.diagnosticWindowDidRequestCopyReport()
        harness.presenter.diagnosticWindowDidRequestSaveReport()
        XCTAssertNil(harness.pasteboard.string(forType: .string))
        XCTAssertTrue(harness.suggestedNames.value.isEmpty)
    }

    func testSaveWritesTheReportToTheChosenFileWithATimestampedSuggestion() async throws {
        let harness = try makeHarness()
        let (_, content) = try await presentedContent(harness)
        let directory = try TempHome.make(for: self)
        let target = directory.appendingPathComponent("relatorio.txt")
        harness.destination.value = target
        harness.presenter.diagnosticWindowDidRequestSaveReport()

        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), content.report)
        let suggested = try XCTUnwrap(harness.suggestedNames.value.first)
        XCTAssertTrue(suggested.hasPrefix("StarkBar-diagnostico-"))
        XCTAssertTrue(suggested.hasSuffix(".txt"))
        XCTAssertTrue(harness.informed.value.isEmpty)
    }

    func testCancellingTheSavePanelWritesNothing() async throws {
        let harness = try makeHarness()
        _ = try await presentedContent(harness)
        harness.destination.value = nil
        harness.presenter.diagnosticWindowDidRequestSaveReport()
        XCTAssertEqual(harness.suggestedNames.value.count, 1)
        XCTAssertTrue(harness.informed.value.isEmpty)
    }

    func testSaveFailureIsReportedToTheUser() async throws {
        let harness = try makeHarness()
        _ = try await presentedContent(harness)
        harness.destination.value = TempHome.unusedURL(named: "missing").appendingPathComponent("x/relatorio.txt")
        harness.presenter.diagnosticWindowDidRequestSaveReport()
        XCTAssertEqual(harness.informed.value.first?.0, Strings.Diagnostics.reportSaveFailure)
    }

    func testShowOnTouchBarCallsBackWithoutNeedingAWindowOnScreen() throws {
        let harness = try makeHarness()
        var calls = 0
        harness.presenter.onShowOnTouchBar = { calls += 1 }
        harness.presenter.diagnosticWindowDidRequestShowOnTouchBar()
        XCTAssertEqual(calls, 1)
    }

    func testHookPreviewShowsTheSummaryAndWritesNothing() throws {
        let harness = try makeHarness()
        harness.presenter.diagnosticWindowDidRequestHookPreview()
        XCTAssertEqual(harness.informed.value.first?.0, Strings.Hooks.previewTitle)
        XCTAssertFalse(FileManager.default.fileExists(atPath: harness.fixture.home.appendingPathComponent(".claude/settings.json").path))
    }

    func testReinstallOnlyWritesAfterConfirmationAndAlwaysInsideTheTemporaryHome() throws {
        let declined = try makeHarness(confirmHooks: false)
        declined.presenter.diagnosticWindowDidRequestHookReinstall()
        XCTAssertTrue(declined.informed.value.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: declined.fixture.home.appendingPathComponent(".claude/settings.json").path))

        let accepted = try makeHarness(confirmHooks: true)
        accepted.presenter.diagnosticWindowDidRequestHookReinstall()
        XCTAssertEqual(accepted.informed.value.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: accepted.fixture.home.appendingPathComponent(".claude/settings.json").path))
    }

    func testSimulationReachesTheCoordinator() throws {
        let harness = try makeHarness()
        harness.presenter.diagnosticWindowDidRequestSimulation(.waiting, mascot: .jarvis)
        let lane = harness.fixture.coordinator.snapshot().lanes.first { $0.mascot == .jarvis }
        XCTAssertEqual(lane?.state, .waiting)
        XCTAssertEqual(harness.fixture.coordinator.snapshot().lanes.first { $0.mascot == .ultron }?.state, .inactive)
    }

    func testRefreshTimerNeverRunsWithoutAVisibleWindow() throws {
        let harness = try makeHarness()
        XCTAssertFalse(harness.presenter.isRefreshTimerRunning)
        _ = harness.presenter.makeWindowController()
        harness.presenter.updateRefreshTimer()
        XCTAssertFalse(harness.presenter.isRefreshTimerRunning, "janela criada mas fora da tela")
        harness.presenter.refresh()
        XCTAssertNil(harness.presenter.lastContent)
        XCTAssertEqual(harness.probes.count, 0)
        harness.presenter.stop()
        XCTAssertFalse(harness.presenter.isRefreshTimerRunning)
    }

    func testEventsReachTheCoordinatorRingEvenWithTheWindowHidden() throws {
        let harness = try makeHarness()
        let controller = harness.presenter.makeWindowController()
        harness.fixture.coordinator.apply(EventFactory.make(.sessionStart))
        XCTAssertEqual(harness.fixture.coordinator.recentEvents.entries.count, 1)
        XCTAssertTrue(controller.contentController.eventsView.allEvents.isEmpty, "fora da tela, a tabela espera a próxima coleta")
    }
}
