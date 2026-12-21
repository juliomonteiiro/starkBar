import Foundation

@MainActor
final class DelayedTask {
    private let time: TimeSource
    private var task: Task<Void, Never>?
    private var generation = 0

    init(time: TimeSource = .system) {
        self.time = time
    }

    var isPending: Bool {
        task != nil
    }

    func schedule(after seconds: TimeInterval, action: @escaping @MainActor () -> Void) {
        cancel()
        let token = generation
        let sleep = time.sleep
        task = Task { [weak self] in
            try? await sleep(seconds)
            guard !Task.isCancelled, let self, self.generation == token else {
                return
            }
            self.task = nil
            action()
        }
    }

    func cancel() {
        generation += 1
        task?.cancel()
        task = nil
    }

    deinit {
        task?.cancel()
    }
}
