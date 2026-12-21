import Foundation

struct SubagentTracker: Equatable, Sendable {
    static let maximumTracked = 32

    private(set) var startOrder: [String] = []
    private(set) var anonymousCount = 0

    var activeIDs: Set<String> {
        Set(startOrder)
    }

    var count: Int {
        startOrder.count + anonymousCount
    }

    func contains(_ id: String) -> Bool {
        startOrder.contains(id)
    }

    mutating func start(id: String?) {
        guard count < Self.maximumTracked else {
            return
        }
        if let id {
            if !startOrder.contains(id) {
                startOrder.append(id)
            }
        } else {
            anonymousCount += 1
        }
    }

    mutating func stop(id: String?) {
        if let id {
            startOrder.removeAll { $0 == id }
        } else if anonymousCount > 0 {
            anonymousCount -= 1
        } else if !startOrder.isEmpty {
            startOrder.removeFirst()
        }
    }

    mutating func reset() {
        startOrder.removeAll()
        anonymousCount = 0
    }
}
