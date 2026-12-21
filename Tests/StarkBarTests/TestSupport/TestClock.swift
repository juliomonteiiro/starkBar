import Foundation
@testable import StarkBarCore

final class TestClock: @unchecked Sendable {
    private struct Waiter {
        let id: UUID
        let deadline: Date
        let continuation: CheckedContinuation<Void, Error>
    }

    private let lock = NSLock()
    private var current: Date
    private var waiters: [Waiter] = []

    init(_ start: Date = EventFactory.epoch) {
        current = start
    }

    var now: Date {
        lock.withLock { current }
    }

    var pendingSleeps: Int {
        lock.withLock { waiters.count }
    }

    var timeSource: TimeSource {
        TimeSource(now: { [self] in now }, sleep: { [self] seconds in try await sleep(seconds) })
    }

    func advance(by seconds: TimeInterval) {
        let due = lock.withLock { () -> [Waiter] in
            current = current.addingTimeInterval(seconds)
            let expired = waiters.filter { $0.deadline <= current }
            waiters.removeAll { waiter in expired.contains { $0.id == waiter.id } }
            return expired
        }
        due.forEach { $0.continuation.resume() }
    }

    func waitForPendingSleeps(_ count: Int = 1, attempts: Int = 2_000) async -> Bool {
        for _ in 0..<attempts {
            if pendingSleeps >= count {
                return true
            }
            await Task.yield()
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        return pendingSleeps >= count
    }

    private func sleep(_ seconds: TimeInterval) async throws {
        guard seconds > 0 else {
            try Task.checkCancellation()
            return
        }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let cancelled = lock.withLock { () -> Bool in
                    if Task.isCancelled {
                        return true
                    }
                    waiters.append(Waiter(id: id, deadline: current.addingTimeInterval(max(seconds, 0)), continuation: continuation))
                    return false
                }
                if cancelled {
                    continuation.resume(throwing: CancellationError())
                }
            }
        } onCancel: {
            let removed = lock.withLock { () -> Waiter? in
                guard let index = waiters.firstIndex(where: { $0.id == id }) else {
                    return nil
                }
                return waiters.remove(at: index)
            }
            removed?.continuation.resume(throwing: CancellationError())
        }
    }
}
