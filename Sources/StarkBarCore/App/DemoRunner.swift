import Foundation

@MainActor
final class DemoRunner {
    private let time: TimeSource
    private var task: Task<Void, Never>?

    init(time: TimeSource = .system) {
        self.time = time
    }

    var isRunning: Bool {
        task != nil
    }

    func run(steps: [DemoStep] = DemoScript.steps, apply: @escaping @MainActor (AssistantEvent) -> Void) {
        cancel()
        let time = time
        let start = time.now()
        task = Task { [weak self] in
            for step in steps {
                do {
                    try await time.sleep(max(step.delay - time.now().timeIntervalSince(start), 0))
                } catch {
                    return
                }
                guard !Task.isCancelled else {
                    return
                }
                DemoScript.events(for: step).forEach(apply)
            }
            self?.task = nil
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}
