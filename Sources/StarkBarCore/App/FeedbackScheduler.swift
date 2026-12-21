import Foundation

@MainActor
final class FeedbackScheduler {
    private let time: TimeSource
    private var pending: [String: DelayedTask] = [:]

    init(time: TimeSource = .system) {
        self.time = time
    }

    var pendingKeys: Set<String> {
        Set(pending.keys)
    }

    func schedule(sessionKey: String, after delay: TimeInterval, action: @escaping @MainActor () -> Void) {
        let task = pending[sessionKey] ?? DelayedTask(time: time)
        pending[sessionKey] = task
        task.schedule(after: delay) { [weak self] in
            self?.pending[sessionKey] = nil
            action()
        }
    }

    func cancelAll() {
        pending.values.forEach { $0.cancel() }
        pending.removeAll()
    }
}
