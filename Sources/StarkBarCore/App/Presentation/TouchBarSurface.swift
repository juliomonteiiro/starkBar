import Foundation

@MainActor
final class TouchBarSurface: PresentationSurfaceController {
    let controller: TouchBarController
    private let bridge: GlobalTouchBarPresenting
    private let recoveryWatcher: RecoveryWatcher

    init(controller: TouchBarController, bridge: GlobalTouchBarPresenting, recoveryWatcher: RecoveryWatcher) {
        self.controller = controller
        self.bridge = bridge
        self.recoveryWatcher = recoveryWatcher
    }

    var surface: PresentationSurface {
        .touchBar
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
    }

    func hide() {
        recoveryWatcher.stop()
        bridge.dismissIfNeeded()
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
