import Foundation

enum SessionTimeouts {
    static let duplicateWindow: TimeInterval = 0.35
    static let orphanWaiting: TimeInterval = 5 * 60
    static let toolInFlightWindow: TimeInterval = 30 * 60
    static let inactiveRetention: TimeInterval = 5 * 60
    static let maximumSessions = 64
    static let expirationCheckInterval: TimeInterval = 20
}
