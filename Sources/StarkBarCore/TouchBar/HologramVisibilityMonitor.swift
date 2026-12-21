import AppKit

@MainActor
struct HologramEnvironment {
    var motion: any MotionPreferenceProviding
    var windowNotifications: NotificationCenter
    var workspaceNotifications: NotificationCenter
    var isWindowVisible: @MainActor (NSWindow) -> Bool

    static var system: HologramEnvironment {
        HologramEnvironment(
            motion: MotionPolicy.system,
            windowNotifications: .default,
            workspaceNotifications: NSWorkspace.shared.notificationCenter,
            isWindowVisible: { $0.occlusionState.contains(.visible) }
        )
    }
}

@MainActor
final class HologramVisibilityMonitor {
    private let environment: HologramEnvironment
    private var observers: [ObserverToken] = []
    private var windowOccluded = false
    private var screensAsleep = false
    private var systemAsleep = false
    var onChange: (@MainActor (Bool) -> Void)?

    init(environment: HologramEnvironment) {
        self.environment = environment
    }

    var isSuspended: Bool {
        windowOccluded || screensAsleep || systemAsleep
    }

    func attach(to window: NSWindow?) {
        let wasSuspended = isSuspended
        observers = []
        windowOccluded = false
        screensAsleep = false
        systemAsleep = false
        if let window {
            observeOcclusion(of: window)
            observeSleep()
        }
        notifyIfChanged(from: wasSuspended)
    }

    private func observeOcclusion(of window: NSWindow) {
        observers.append(observe(environment.windowNotifications, NSWindow.didChangeOcclusionStateNotification, object: window) { [weak self, weak window] in
            guard let self, let window else {
                return
            }
            self.update { $0.windowOccluded = !self.environment.isWindowVisible(window) }
        })
    }

    private func observeSleep() {
        let center = environment.workspaceNotifications
        let table: [(Notification.Name, ReferenceWritableKeyPath<HologramVisibilityMonitor, Bool>, Bool)] = [
            (NSWorkspace.screensDidSleepNotification, \.screensAsleep, true),
            (NSWorkspace.screensDidWakeNotification, \.screensAsleep, false),
            (NSWorkspace.willSleepNotification, \.systemAsleep, true),
            (NSWorkspace.didWakeNotification, \.systemAsleep, false)
        ]
        for (name, flag, value) in table {
            observers.append(observe(center, name) { [weak self] in
                self?.update { $0[keyPath: flag] = value }
            })
        }
    }

    private func update(_ change: (HologramVisibilityMonitor) -> Void) {
        let wasSuspended = isSuspended
        change(self)
        notifyIfChanged(from: wasSuspended)
    }

    private func notifyIfChanged(from wasSuspended: Bool) {
        if isSuspended != wasSuspended {
            onChange?(isSuspended)
        }
    }

    private func observe(
        _ center: NotificationCenter,
        _ name: Notification.Name,
        object: AnyObject? = nil,
        handler: @escaping @MainActor () -> Void
    ) -> ObserverToken {
        ObserverToken(center: center, name: name, object: object) { _ in
            if Thread.isMainThread {
                MainActor.assumeIsolated { handler() }
            } else {
                Task { @MainActor in handler() }
            }
        }
    }
}
