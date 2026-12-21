import Foundation
@testable import StarkBarCore

extension SessionManager {
    @discardableResult
    func applying(_ event: AssistantEvent) -> SessionSnapshot {
        apply(event, now: event.receivedAt)
    }
}
