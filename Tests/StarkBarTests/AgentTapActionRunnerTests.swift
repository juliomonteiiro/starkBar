import XCTest
@testable import StarkBarCore

@MainActor
private final class FakeTapSystem: TapActionSystem {
    var openedURLs: [URL] = []
    var openedFolders: [(URL, String)] = []
    var copied: [String] = []
    var launches: [(URL, [String])] = []
    var directories: Set<String> = []
    var launchSucceeds = true
    var openSucceeds = true

    func open(url: URL) -> Bool {
        openedURLs.append(url)
        return openSucceeds
    }

    func isDirectory(_ url: URL) -> Bool {
        directories.contains(url.path)
    }

    func open(folder: URL, withApplicationBundleIdentifier bundleIdentifier: String) -> Bool {
        openedFolders.append((folder, bundleIdentifier))
        return openSucceeds
    }

    func copyToPasteboard(_ text: String) {
        copied.append(text)
    }

    func launch(executable: URL, arguments: [String]) -> Bool {
        launches.append((executable, arguments))
        return launchSucceeds
    }
}

@MainActor
final class AgentTapActionRunnerTests: XCTestCase {
    private var system = FakeTapSystem()
    private var workspace = FakeWorkspace()
    private var runner: AgentTapActionRunner!
    private var openedPreferences: [MascotKind] = []
    private var diagnosticsOpened = 0
    private var workingDirectory: String?
    private var current = StarkBarPreferences()

    override func setUp() async throws {
        system = FakeTapSystem()
        workspace = FakeWorkspace()
        openedPreferences = []
        diagnosticsOpened = 0
        workingDirectory = nil
        current = StarkBarPreferences()
        runner = AgentTapActionRunner(focus: AppFocusService(workspace: workspace), system: system)
        runner.handlers.openPreferences = { [unowned self] in openedPreferences.append($0) }
        runner.handlers.openDiagnostics = { [unowned self] in diagnosticsOpened += 1 }
        runner.handlers.statusSummary = { "resumo de \($0.displayName)" }
        runner.handlers.latestWorkingDirectory = { [unowned self] _ in workingDirectory }
        runner.handlers.updatePreferences = { [unowned self] mutate in mutate(&current) }
    }

    private func run(_ action: TapAction, configure: (inout AgentPreferences) -> Void = { _ in }) -> AgentTapActionRunner.Outcome {
        run(.jarvis, action, configure: configure)
    }

    private func run(_ mascot: MascotKind, _ action: TapAction, configure: (inout AgentPreferences) -> Void = { _ in }) -> AgentTapActionRunner.Outcome {
        current[agent: mascot].tapAction = action
        configure(&current[agent: mascot])
        return runner.run(mascot: mascot, preferences: current)
    }

    func testNoneDoesNothing() {
        XCTAssertEqual(run(.none), .none)
        XCTAssertEqual(workspace.totalCalls, 0)
        XCTAssertTrue(system.openedURLs.isEmpty && system.copied.isEmpty && system.launches.isEmpty)
    }

    func testEachAgentFocusesItsOwnApp() {
        workspace.runningResult = .activated
        XCTAssertEqual(run(.jarvis, .focusApp), .focus(.activated))
        XCTAssertEqual(run(.ultron, .focusApp), .focus(.activated))
        XCTAssertEqual(run(.friday, .focusApp) { $0.focusBundleIdentifier = "com.apple.dt.Xcode" }, .focus(.activated))
        XCTAssertEqual(workspace.activateCalls, [
            AgentPreferences.DefaultApps.terminal,
            AgentPreferences.DefaultApps.cursor,
            "com.apple.dt.Xcode"
        ])
    }

    func testFocusRespectsLaunchIfClosed() {
        workspace.runningResult = .notRunning
        current.tap.launchIfClosed = false
        XCTAssertEqual(run(.focusApp), .focus(.notRunning))
        XCTAssertTrue(workspace.openedURLs.isEmpty)
    }

    func testOpenProjectOpensTheSessionFolderInTheAgentApp() {
        system.directories = ["/tmp/projeto"]
        workingDirectory = "/tmp/projeto"
        XCTAssertEqual(run(.ultron, .openProject), .projectOpened)
        XCTAssertEqual(system.openedFolders.map(\.0.path), ["/tmp/projeto"])
        XCTAssertEqual(system.openedFolders.map(\.1), [AgentPreferences.DefaultApps.cursor])
    }

    func testOpenProjectFallsBackToFocusWithoutAKnownFolder() {
        workspace.runningResult = .activated
        XCTAssertEqual(run(.openProject), .projectUnknown(.activated))
        workingDirectory = "relativo/pasta"
        XCTAssertEqual(run(.openProject), .projectUnknown(.activated))
        workingDirectory = "/tmp/inexistente"
        XCTAssertEqual(run(.openProject), .projectUnknown(.activated))
        XCTAssertTrue(system.openedFolders.isEmpty)
    }

    func testOpenProjectReportsFailure() {
        system.directories = ["/tmp/projeto"]
        system.openSucceeds = false
        workingDirectory = "/tmp/projeto"
        XCTAssertEqual(run(.openProject), .projectFailed)
    }

    func testPreferencesDiagnosticsAndSummaryActions() {
        XCTAssertEqual(run(.edith, .openPreferences), .preferencesOpened)
        XCTAssertEqual(openedPreferences, [.edith])
        XCTAssertEqual(run(.openDiagnostics), .diagnosticsOpened)
        XCTAssertEqual(diagnosticsOpened, 1)
        XCTAssertEqual(run(.vision, .copyStatus), .statusCopied)
        XCTAssertEqual(system.copied, ["resumo de VISION"])
    }

    func testMuteAndPauseToggleOnlyTheTappedAgent() {
        XCTAssertEqual(run(.jarvis, .toggleMute), .muteToggled(isMuted: true))
        XCTAssertTrue(current[agent: .jarvis].isMuted)
        XCTAssertEqual(runner.run(mascot: .jarvis, preferences: current), .muteToggled(isMuted: false))
        XCTAssertFalse(current[agent: .jarvis].isMuted)

        XCTAssertEqual(run(.friday, .togglePause), .pauseToggled(isPaused: true))
        XCTAssertTrue(current[agent: .friday].isPaused)
        XCTAssertFalse(current[agent: .jarvis].isPaused)
        XCTAssertFalse(current[agent: .edith].isPaused)
    }

    func testOpenURLAcceptsOnlyHTTPAndHTTPS() {
        XCTAssertEqual(run(.openURL) { $0.tapURL = "https://exemplo.com/a?b=1" }, .urlOpened)
        XCTAssertEqual(system.openedURLs.map(\.absoluteString), ["https://exemplo.com/a?b=1"])
        for rejected in ["file:///etc/passwd", "javascript:alert(1)", "x-apple.systempreferences:", "https://", "exemplo.com", "https://a b.com", ""] {
            XCTAssertEqual(run(.openURL) { $0.tapURL = rejected }, .invalidURL, rejected)
        }
        XCTAssertEqual(run(.openURL) { $0.tapURL = nil }, .invalidURL)
        XCTAssertEqual(system.openedURLs.count, 1)
    }

    func testShortcutRunsWithoutShellAndWithArgumentsAsArray() {
        XCTAssertEqual(run(.runShortcut) { $0.shortcutName = "Meu atalho; rm -rf /" }, .shortcutStarted)
        XCTAssertEqual(system.launches.count, 1)
        XCTAssertEqual(system.launches[0].0.path, "/usr/bin/shortcuts")
        XCTAssertEqual(system.launches[0].1, ["run", "Meu atalho; rm -rf /"])
    }

    func testInvalidShortcutNamesNeverLaunch() {
        for rejected in ["", "   ", "-h", "--help", "linha\nquebrada", String(repeating: "a", count: 81)] {
            XCTAssertEqual(run(.runShortcut) { $0.shortcutName = rejected }, .invalidShortcut, rejected)
        }
        XCTAssertEqual(run(.runShortcut) { $0.shortcutName = nil }, .invalidShortcut)
        XCTAssertTrue(system.launches.isEmpty)
        system.launchSucceeds = false
        XCTAssertEqual(run(.runShortcut) { $0.shortcutName = "Ok" }, .shortcutFailed)
    }

    func testEmptyAppReportsNoAppConfiguredWithoutTouchingTheWorkspace() {
        XCTAssertEqual(run(.focusApp) { $0.focusBundleIdentifier = "" }, .focus(.noAppConfigured))
        XCTAssertEqual(workspace.totalCalls, 0)
    }
}
