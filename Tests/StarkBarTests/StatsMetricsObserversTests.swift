import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class StatsMetricsObserversTests: XCTestCase {
    private func makeRig() throws -> (coordinator: AssistantCoordinator, provider: FakeSystemMetricsProvider) {
        let provider = FakeSystemMetricsProvider()
        let fixture = try CoordinatorFixture.make(
            for: self,
            preferences: StatsFixtures.preferences(StatsFixtures.stats()),
            ephemeralPort: true,
            metrics: provider
        )
        return (fixture.coordinator, provider)
    }

    func testEveryObserverReceivesEverySnapshotInRegistrationOrder() throws {
        let rig = try makeRig()
        var order: [String] = []
        let first = rig.coordinator.observeMetrics { _ in order.append("a") }
        let second = rig.coordinator.observeMetrics { _ in order.append("b") }
        XCTAssertEqual(rig.coordinator.metricsObserverCount, 2)

        rig.provider.emit(StatsFixtures.calm)
        rig.provider.emit(StatsFixtures.mixed)
        XCTAssertEqual(order, ["a", "b", "a", "b"])
        withExtendedLifetime((first, second)) {}
    }

    func testTheSingleClosureKeepsWorkingNextToObservers() throws {
        let rig = try makeRig()
        var single: [MetricsSnapshot] = []
        var observed: [MetricsSnapshot] = []
        rig.coordinator.onMetricsSnapshot = { single.append($0) }
        let observation = rig.coordinator.observeMetrics { observed.append($0) }

        rig.provider.emit(StatsFixtures.calm)
        XCTAssertEqual(single, [StatsFixtures.calm])
        XCTAssertEqual(observed, [StatsFixtures.calm])
        XCTAssertEqual(rig.coordinator.presentation.metrics, StatsFixtures.calm)

        rig.coordinator.onMetricsSnapshot = nil
        rig.provider.emit(StatsFixtures.mixed)
        XCTAssertEqual(single, [StatsFixtures.calm])
        XCTAssertEqual(observed, [StatsFixtures.calm, StatsFixtures.mixed])
        observation.cancel()
    }

    func testCancellingStopsDeliveryIsIdempotentAndOnlyAffectsThatObserver() throws {
        let rig = try makeRig()
        var kept = 0
        var dropped = 0
        _ = rig.coordinator.observeMetrics { _ in kept += 1 }
        let observation = rig.coordinator.observeMetrics { _ in dropped += 1 }
        XCTAssertTrue(observation.isActive)

        rig.provider.emit(StatsFixtures.calm)
        observation.cancel()
        observation.cancel()
        XCTAssertFalse(observation.isActive)
        rig.provider.emit(StatsFixtures.mixed)

        XCTAssertEqual(kept, 2)
        XCTAssertEqual(dropped, 1)
        XCTAssertEqual(rig.coordinator.metricsObserverCount, 1)
    }

    func testAnObserverMayCancelItselfOrAnotherDuringDelivery() throws {
        let rig = try makeRig()
        var received: [String] = []
        var secondObservation: MetricsObservation?
        var firstObservation: MetricsObservation?
        firstObservation = rig.coordinator.observeMetrics { _ in
            received.append("first")
            secondObservation?.cancel()
            firstObservation?.cancel()
        }
        secondObservation = rig.coordinator.observeMetrics { _ in received.append("second") }

        rig.provider.emit(StatsFixtures.calm)
        rig.provider.emit(StatsFixtures.mixed)
        XCTAssertEqual(received, ["first", "second"])
        XCTAssertEqual(rig.coordinator.metricsObserverCount, 0)
    }

    func testObservationsDoNotKeepTheCoordinatorAlive() throws {
        let provider = FakeSystemMetricsProvider()
        var observation: MetricsObservation?
        weak var weakCoordinator: AssistantCoordinator?
        try autoreleasepool {
            let home = try TempHome.make(for: self)
            var preferences = StatsFixtures.preferences(StatsFixtures.stats())
            preferences.serverPort = 0
            var coordinator: AssistantCoordinator? = AssistantCoordinator(
                preferences: preferences,
                globalBridge: FakeGlobalBridge(),
                hookManagerFactory: { TempHome.makeManager(home: home, port: $0) },
                metrics: provider
            )
            weakCoordinator = coordinator
            observation = coordinator?.observeMetrics { _ in }
            coordinator?.stop()
            coordinator = nil
        }
        XCTAssertNil(weakCoordinator)
        observation?.cancel()
    }

    func testStatusAndVisibilityPassThroughToTheProvider() throws {
        let rig = try makeRig()
        rig.coordinator.setMetricsVisible(true, forSurface: StatsSurfaceID.preferencesPreview)
        XCTAssertEqual(rig.coordinator.metricsStatus.visibleSurfaces, [StatsSurfaceID.preferencesPreview])
        XCTAssertEqual(rig.coordinator.metricsStatus.presentedSurfaces, [])
        XCTAssertEqual(rig.coordinator.metricsStatus.orderedSurfaces, [StatsSurfaceID.preferencesPreview])

        rig.provider.runtimeStatusOverride = MetricsRuntimeStatus(isRunning: true, sampleCount: 4, averageSampleCost: 0.002)
        XCTAssertEqual(rig.coordinator.metricsStatus.sampleCount, 4)
        XCTAssertTrue(rig.coordinator.metricsStatus.isRunning)
    }

    func testTheIdleProviderReportsAnEmptyStatus() throws {
        let fixture = try CoordinatorFixture.make(for: self, ephemeralPort: true)
        XCTAssertEqual(fixture.coordinator.metricsStatus, MetricsRuntimeStatus())
    }

    func testPresentedSurfacesFollowTheCanonicalOrderAndSkipThePreview() {
        let status = MetricsRuntimeStatus(visibleSurfaces: ["preferencesPreview", "menuBar", "touchBar"])
        XCTAssertEqual(status.presentedSurfaces, ["touchBar", "menuBar"])
        XCTAssertEqual(status.orderedSurfaces, ["touchBar", "menuBar", "preferencesPreview"])
    }
}
