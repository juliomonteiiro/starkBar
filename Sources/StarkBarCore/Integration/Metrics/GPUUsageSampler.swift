import Foundation
import IOKit

protocol IORegistryReading: Sendable {
    func acceleratorStatistics() -> [[String: Double]]?
}

struct SystemIORegistryReader: IORegistryReading {
    func acceleratorStatistics() -> [[String: Double]]? {
        guard let matching = IOServiceMatching("IOAccelerator") else {
            return nil
        }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }
        var result: [[String: Double]] = []
        while true {
            let entry = IOIteratorNext(iterator)
            if entry == 0 {
                break
            }
            defer { IOObjectRelease(entry) }
            guard let property = IORegistryEntryCreateCFProperty(entry, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue(),
                  let dictionary = property as? [String: Any] else {
                continue
            }
            var numbers: [String: Double] = [:]
            for (key, value) in dictionary {
                if let number = value as? NSNumber {
                    numbers[key] = number.doubleValue
                }
            }
            result.append(numbers)
        }
        return result
    }
}

struct GPUUsageSampler: Sendable {
    static let utilizationKeys = ["Device Utilization %", "GPU Activity(%)", "GPU Core Utilization", "hardwareUtilization"]

    private let reader: IORegistryReading

    init(reader: IORegistryReading = SystemIORegistryReader()) {
        self.reader = reader
    }

    static func utilizationPercent(in statistics: [String: Double]) -> Double? {
        for key in utilizationKeys {
            guard let raw = statistics[key], raw.isFinite, raw >= 0 else {
                continue
            }
            let percent = raw > 100 ? raw / 10_000_000 : raw
            return min(percent, 100)
        }
        return nil
    }

    func sample() -> MetricReading {
        guard let accelerators = reader.acceleratorStatistics(), !accelerators.isEmpty else {
            return .unavailable(.gpu, .sensorMissing)
        }
        let utilizations = accelerators.compactMap(Self.utilizationPercent(in:))
        guard let busiest = utilizations.max() else {
            return .unavailable(.gpu, .sensorMissing)
        }
        return .percent(.gpu, fraction: busiest / 100)
    }
}
