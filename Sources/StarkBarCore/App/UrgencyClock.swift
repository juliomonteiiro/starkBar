import Foundation

@MainActor
final class UrgencyClock {
    private static let boundaryMargin: TimeInterval = 0.05
    private static let minimumDelay: TimeInterval = 0.1

    private let delayed: DelayedTask

    init(time: TimeSource = .system) {
        delayed = DelayedTask(time: time)
    }

    func schedule(after seconds: TimeInterval?, action: @escaping @MainActor () -> Void) {
        guard let seconds else {
            delayed.cancel()
            return
        }
        delayed.schedule(after: max(seconds + Self.boundaryMargin, Self.minimumDelay), action: action)
    }

    func cancel() {
        delayed.cancel()
    }
}
