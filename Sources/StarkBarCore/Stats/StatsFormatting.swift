import Foundation

enum TemperatureUnit: String, Codable, CaseIterable, Sendable {
    case celsius
    case fahrenheit

    var symbol: String {
        self == .celsius ? "°C" : "°F"
    }

    func value(fromCelsius celsius: Double) -> Double {
        self == .celsius ? celsius : celsius * 9 / 5 + 32
    }
}

enum StatsFormatting {
    static let placeholder = "—"

    static func percent(fraction: Double) -> String {
        guard fraction.isFinite else {
            return placeholder
        }
        return percent(points: min(max(fraction, 0), 1) * 100)
    }

    static func percent(points: Double) -> String {
        guard points.isFinite else {
            return placeholder
        }
        return "\(roundedInteger(min(max(points, 0), 100)))%"
    }

    static func temperature(celsius: Double, unit: TemperatureUnit) -> String {
        guard celsius.isFinite else {
            return placeholder
        }
        return "\(roundedInteger(unit.value(fromCelsius: celsius)))\(unit.symbol)"
    }

    static func networkRate(bytesPerSecond: Double) -> String {
        guard bytesPerSecond.isFinite else {
            return placeholder
        }
        let kilobytes = max(bytesPerSecond, 0) / 1_000
        if kilobytes.rounded() < 1_000 {
            return "\(decimalText(kilobytes)) \(Strings.Stats.kilobytesPerSecond)"
        }
        let megabytes = kilobytes / 1_000
        if megabytes.rounded() < 1_000 {
            return "\(decimalText(megabytes)) \(Strings.Stats.megabytesPerSecond)"
        }
        return "\(decimalText(megabytes / 1_000)) \(Strings.Stats.gigabytesPerSecond)"
    }

    static func rpm(_ value: Double) -> String {
        guard value.isFinite else {
            return placeholder
        }
        return "\(roundedInteger(max(value, 0))) \(Strings.Stats.rpmUnit)"
    }

    static func battery(fraction: Double, isCharging: Bool) -> String {
        let text = percent(fraction: fraction)
        return isCharging && text != placeholder ? "\(text) ⚡" : text
    }

    static func text(for reading: MetricReading, temperatureUnit: TemperatureUnit = .celsius) -> String {
        guard let value = reading.value else {
            return placeholder
        }
        switch reading.metric {
        case .temperature:
            return temperature(celsius: value.raw, unit: temperatureUnit)
        case .network:
            return networkRate(bytesPerSecond: value.raw)
        case .fan:
            return rpm(value.raw)
        case .battery:
            return battery(fraction: value.raw / 100, isCharging: value.isCharging)
        case .cpu, .memory, .gpu, .storage:
            return percent(points: value.raw)
        }
    }

    private static func roundedInteger(_ value: Double) -> Int {
        Int(min(max(value, -1e9), 1e9).rounded())
    }

    private static func decimalText(_ value: Double) -> String {
        if value >= 9.95 || value < 0.05 {
            return String(roundedInteger(value))
        }
        let tenths = Int((value * 10).rounded())
        return "\(tenths / 10),\(tenths % 10)"
    }
}
