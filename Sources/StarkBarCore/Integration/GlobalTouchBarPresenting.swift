import AppKit
import Foundation

@MainActor
protocol GlobalTouchBarPresenting: AnyObject {
    var isAvailable: Bool { get }
    var isPresenting: Bool { get }
    var isOnScreen: Bool { get }
    var lastPresentAt: Date { get }
    var lastError: String? { get }

    @discardableResult
    func present(_ touchBar: NSTouchBar) -> Bool

    @discardableResult
    func forcePresent(_ touchBar: NSTouchBar) -> Bool

    @discardableResult
    func reassert() -> Bool

    func dismiss()
    func dismissIfNeeded()
    func presentDiagnosticBar() -> Bool
}

extension GlobalTouchBarPresenting {
    var isOnScreen: Bool {
        isPresenting
    }
}
