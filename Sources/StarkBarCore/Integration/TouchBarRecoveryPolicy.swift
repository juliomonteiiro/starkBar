import Foundation

enum TouchBarRecoveryPolicy {
    static func shouldRefresh(
        now: Date,
        lastPresentAt: Date,
        interval: TimeInterval,
        isPresenting: Bool,
        hasVisibleLanes: Bool,
        isOnScreen: Bool = false,
        hiddenSince: Date? = nil
    ) -> Bool {
        guard isPresenting, hasVisibleLanes, !isOnScreen else {
            return false
        }
        let reference = max(lastPresentAt, hiddenSince ?? lastPresentAt)
        return now.timeIntervalSince(reference) >= interval
    }
}
