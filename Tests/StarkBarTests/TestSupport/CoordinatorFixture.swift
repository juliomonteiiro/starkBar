import XCTest
@testable import StarkBarCore

@MainActor
struct CoordinatorFixture {
    let coordinator: AssistantCoordinator
    let bridge: FakeGlobalBridge
    let home: URL
    let clock: TestClock
    let workspace: FakeWorkspace

    static func make(
        for testCase: XCTestCase,
        preferences: StarkBarPreferences = .standard,
        ephemeralPort: Bool = false,
        clock: TestClock = TestClock(),
        bridge: FakeGlobalBridge? = nil,
        workspace: FakeWorkspace = FakeWorkspace(),
        metrics: (any SystemMetricsProviding)? = nil
    ) throws -> CoordinatorFixture {
        let home = try TempHome.make(for: testCase)
        let bridge = bridge ?? FakeGlobalBridge(clock: clock)
        var preferences = preferences
        if ephemeralPort {
            preferences.serverPort = 0
        }
        let coordinator = AssistantCoordinator(
            preferences: preferences,
            globalBridge: bridge,
            hookManagerFactory: { TempHome.makeManager(home: home, port: $0) },
            serverFactory: { LocalHTTPServer(port: $0) },
            time: clock.timeSource,
            appFocus: AppFocusService(workspace: workspace),
            metrics: metrics
        )
        testCase.addTeardownBlock {
            await MainActor.run { coordinator.stop() }
        }
        return CoordinatorFixture(coordinator: coordinator, bridge: bridge, home: home, clock: clock, workspace: workspace)
    }
}
