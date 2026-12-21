import Foundation

final class ObserverToken: @unchecked Sendable {
    private let center: NotificationCenter
    private let token: NSObjectProtocol

    init(
        center: NotificationCenter = .default,
        name: Notification.Name,
        object: AnyObject? = nil,
        queue: OperationQueue? = nil,
        using block: @escaping @Sendable (Notification) -> Void
    ) {
        self.center = center
        token = center.addObserver(forName: name, object: object, queue: queue, using: block)
    }

    deinit {
        center.removeObserver(token)
    }
}
