import Foundation

enum SystemMetric: String, Codable, CaseIterable, Sendable {
    case cpu
    case memory
    case gpu
    case storage
    case temperature
    case network
    case battery
    case fan

    static let defaultOrder: [SystemMetric] = [.cpu, .memory, .gpu, .storage, .temperature, .network, .battery, .fan]

    static let enabledByDefault: Set<SystemMetric> = [.cpu, .memory, .gpu, .storage, .temperature]

    var isEnabledByDefault: Bool {
        Self.enabledByDefault.contains(self)
    }

    var displayName: String {
        Strings.Stats.metricName(self)
    }

    var shortLabel: String {
        Strings.Stats.metricShortLabel(self)
    }

    var hasThresholds: Bool {
        switch self {
        case .cpu, .memory, .gpu, .storage, .temperature:
            return true
        case .network, .battery, .fan:
            return false
        }
    }
}
