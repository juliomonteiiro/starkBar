import XCTest

extension XCTestCase {
    func waitUntil(
        _ description: String,
        timeout: TimeInterval = 5,
        file: StaticString = #filePath,
        line: UInt = #line,
        condition: @escaping @Sendable () -> Bool
    ) {
        let satisfied = expectation(description: description)
        let poll = DispatchQueue(label: "starkbar.tests.poll")
        let state = PollState()
        @Sendable func check() {
            if condition() {
                if state.markFulfilled() {
                    satisfied.fulfill()
                }
            } else if !state.isFulfilled {
                poll.asyncAfter(deadline: .now() + 0.01, execute: check)
            }
        }
        poll.async(execute: check)
        let result = XCTWaiter().wait(for: [satisfied], timeout: timeout)
        state.stop()
        if result != .completed {
            XCTFail("tempo esgotado esperando: \(description)", file: file, line: line)
        }
    }
}

private final class PollState: @unchecked Sendable {
    private let lock = NSLock()
    private var fulfilled = false

    var isFulfilled: Bool {
        lock.withLock { fulfilled }
    }

    func markFulfilled() -> Bool {
        lock.withLock {
            guard !fulfilled else { return false }
            fulfilled = true
            return true
        }
    }

    func stop() {
        lock.withLock { fulfilled = true }
    }
}

@MainActor
func waitUntilOnMain(timeout: TimeInterval = 5, condition: @MainActor () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() >= deadline {
            return false
        }
        try? await Task.sleep(nanoseconds: 2_000_000)
    }
    return true
}
