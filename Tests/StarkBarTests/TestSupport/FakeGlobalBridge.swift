import AppKit
@testable import StarkBarCore

@MainActor
final class FakeGlobalBridge: GlobalTouchBarPresenting {
    var isAvailable = true
    var isPresenting = false
    var isOnScreen = false
    var lastPresentAt = Date.distantPast
    var lastError: String?
    var forceResult = true
    private let now: @Sendable () -> Date
    private(set) var presentCount = 0
    private(set) var forceCount = 0
    private(set) var reassertCount = 0
    private(set) var dismissCount = 0

    init(now: @escaping @Sendable () -> Date = { Date() }) {
        self.now = now
    }

    convenience init(clock: TestClock) {
        self.init(now: { clock.now })
    }

    func present(_ touchBar: NSTouchBar) -> Bool {
        presentCount += 1
        isPresenting = true
        lastPresentAt = now()
        return true
    }

    func forcePresent(_ touchBar: NSTouchBar) -> Bool {
        forceCount += 1
        guard forceResult else {
            return false
        }
        isPresenting = true
        lastPresentAt = now()
        return true
    }

    func reassert() -> Bool {
        reassertCount += 1
        lastPresentAt = now()
        return true
    }

    func dismiss() {
        dismissCount += 1
        isPresenting = false
    }

    func dismissIfNeeded() {
        if isPresenting {
            dismiss()
        }
    }

    func presentDiagnosticBar() -> Bool {
        true
    }
}
