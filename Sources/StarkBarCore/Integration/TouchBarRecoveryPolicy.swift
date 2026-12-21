import Foundation

enum TouchBarRecoveryPolicy {
    static func shouldRefresh(
        now: Date,
        lastPresentAt: Date,
        interval: TimeInterval,
        isPresenting: Bool,
        hasVisibleLanes: Bool
    ) -> Bool {
        guard isPresenting, hasVisibleLanes else {
            return false
        }
        return now.timeIntervalSince(lastPresentAt) >= interval
    }
}
