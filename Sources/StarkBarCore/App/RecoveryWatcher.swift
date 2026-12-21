import Foundation

@MainActor
final class RecoveryWatcher {
    private static let tickInterval: TimeInterval = 1

    private let bridge: GlobalTouchBarPresenting
    private let time: TimeSource
    private let hasVisibleLanes: @MainActor () -> Bool
    private var wantsRunning = false
    private(set) var interval: TimeInterval?
    private(set) var timer: Timer?

    init(
        bridge: GlobalTouchBarPresenting,
        interval: TimeInterval? = TouchBarPreferences.Defaults.recoverySeconds,
        time: TimeSource = .system,
        hasVisibleLanes: @escaping @MainActor () -> Bool
    ) {
        self.bridge = bridge
        self.interval = interval
        self.time = time
        self.hasVisibleLanes = hasVisibleLanes
    }

    var isRunning: Bool {
        timer != nil
    }

    var isEnabled: Bool {
        interval != nil
    }

    func start() {
        wantsRunning = true
        syncTimer()
    }

    func stop() {
        wantsRunning = false
        syncTimer()
    }

    func configure(interval newInterval: TimeInterval?) {
        interval = newInterval
        syncTimer()
    }

    @discardableResult
    func recoverIfNeeded(now: Date? = nil) -> Bool {
        guard let interval else {
            return false
        }
        let shouldRefresh = TouchBarRecoveryPolicy.shouldRefresh(
            now: now ?? time.now(),
            lastPresentAt: bridge.lastPresentAt,
            interval: interval,
            isPresenting: bridge.isPresenting,
            hasVisibleLanes: hasVisibleLanes()
        )
        guard shouldRefresh else {
            return false
        }
        return bridge.reassert()
    }

    private func syncTimer() {
        guard wantsRunning, interval != nil else {
            timer?.invalidate()
            timer = nil
            return
        }
        guard timer == nil else {
            return
        }
        timer = CommonModeTimer.schedule(interval: Self.tickInterval) { [weak self] in
            self?.recoverIfNeeded()
        }
    }
}
