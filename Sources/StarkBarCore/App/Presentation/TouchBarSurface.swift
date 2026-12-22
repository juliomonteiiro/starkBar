import Foundation

@MainActor
final class TouchBarSurface: PresentationSurfaceController, StatsPresentingSurface {
    let controller: TouchBarController
    private let bridge: GlobalTouchBarPresenting
    private let recoveryWatcher: RecoveryWatcher
    private var reportedStatsVisibility = false

    var onStatsVisibilityChange: (@MainActor (Bool) -> Void)?

    init(controller: TouchBarController, bridge: GlobalTouchBarPresenting, recoveryWatcher: RecoveryWatcher) {
        self.controller = controller
        self.bridge = bridge
        self.recoveryWatcher = recoveryWatcher
    }

    var surface: PresentationSurface {
        .touchBar
    }

    var statsSurfaceID: String {
        StatsSurfaceID.touchBar
    }

    var isPresented: Bool {
        bridge.isPresenting
    }

    var staysPresentWhenIdle: Bool {
        false
    }

    var onTap: (@MainActor (MascotKind) -> Void)? {
        get { controller.onTap }
        set { controller.onTap = newValue }
    }

    func show() {
        if bridge.isAvailable {
            bridge.present(controller.globalTouchBar)
        } else {
            Logger.warning("Integração global indisponível; a Touch Bar pública permanece como fallback.")
        }
        recoveryWatcher.start()
        reportStatsVisibility(bridge.isAvailable)
    }

    func hide() {
        recoveryWatcher.stop()
        bridge.dismissIfNeeded()
        reportStatsVisibility(false)
    }

    func recover() {
        if bridge.isPresenting {
            bridge.reassert()
        } else {
            show()
        }
    }

    func update(lanes: [AgentLane]) {
        controller.update(lanes: lanes)
    }

    func apply(preferences: StarkBarPreferences) {
        controller.apply(preferences: preferences)
    }

    func update(metrics: MetricsSnapshot) {
        controller.update(metrics: metrics)
    }

    private func reportStatsVisibility(_ visible: Bool) {
        guard visible != reportedStatsVisibility else {
            return
        }
        reportedStatsVisibility = visible
        onStatsVisibilityChange?(visible)
    }

    func refreshMotion() {
        controller.refreshMotion()
    }

    func pulseActivity(for mascot: MascotKind) {
        controller.pulseActivity(for: mascot)
    }

    func glitchFailure(for mascot: MascotKind) {
        controller.glitchFailure(for: mascot)
    }
}
