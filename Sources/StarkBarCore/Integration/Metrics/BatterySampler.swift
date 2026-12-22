import Foundation
import IOKit.ps

struct PowerSourceInfo: Equatable, Sendable {
    var isInternalBattery: Bool
    var isPresent: Bool
    var currentCapacity: Int
    var maxCapacity: Int
    var isCharging: Bool

    init(isInternalBattery: Bool = true, isPresent: Bool = true, currentCapacity: Int, maxCapacity: Int = 100, isCharging: Bool = false) {
        self.isInternalBattery = isInternalBattery
        self.isPresent = isPresent
        self.currentCapacity = currentCapacity
        self.maxCapacity = maxCapacity
        self.isCharging = isCharging
    }
}

protocol PowerSourceReading: Sendable {
    func powerSources() -> [PowerSourceInfo]?
}

struct SystemPowerSourceReader: PowerSourceReading {
    func powerSources() -> [PowerSourceInfo]? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return nil
        }
        return list.compactMap { source in
            guard let description = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any] else {
                return nil
            }
            return PowerSourceInfo(
                isInternalBattery: (description[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType,
                isPresent: (description[kIOPSIsPresentKey] as? Bool) ?? true,
                currentCapacity: (description[kIOPSCurrentCapacityKey] as? Int) ?? 0,
                maxCapacity: (description[kIOPSMaxCapacityKey] as? Int) ?? 0,
                isCharging: (description[kIOPSIsChargingKey] as? Bool) ?? false
            )
        }
    }
}

struct BatterySampler: Sendable {
    private let reader: PowerSourceReading

    init(reader: PowerSourceReading = SystemPowerSourceReader()) {
        self.reader = reader
    }

    func sample() -> MetricReading {
        guard let sources = reader.powerSources() else {
            return .unavailable(.battery, .sensorMissing)
        }
        guard let battery = sources.first(where: { $0.isInternalBattery && $0.isPresent }) else {
            return .unavailable(.battery, .sensorMissing)
        }
        guard battery.maxCapacity > 0, battery.currentCapacity >= 0 else {
            return .unavailable(.battery, .sensorMissing)
        }
        return .battery(fraction: Double(battery.currentCapacity) / Double(battery.maxCapacity), isCharging: battery.isCharging)
    }
}
