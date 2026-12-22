import Foundation

enum MetricUnavailableReason: String, Codable, CaseIterable, Sendable {
    case sensorMissing
    case notSupportedOnThisMac
    case permissionDenied
    case notYetSampled
    case disabled

    var message: String {
        Strings.Stats.reasonMessage(self)
    }
}
