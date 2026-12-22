import Foundation

struct ThermalSampler: Sendable {
    static let cpuTemperatureKeys = ["TC0P", "TC0D", "TC0E", "TC0F", "TCXC", "TC1C"]
    static let gpuTemperatureKeys = ["TG0P", "TG0D", "TGDD"]
    static let fanCountKey = "FNum"
    static let maximumFanCount = 4
    static let plausibleTemperature: ClosedRange<Double> = 0...130
    static let plausibleFanRPM: ClosedRange<Double> = 0...20_000

    private let reader: SMCReading
    private let isAppleSilicon: Bool

    init(reader: SMCReading = SystemSMCReader(), isAppleSilicon: Bool = HardwareTraits.isAppleSilicon) {
        self.reader = reader
        self.isAppleSilicon = isAppleSilicon
    }

    func sample(_ metric: SystemMetric) -> MetricReading {
        switch metric {
        case .temperature:
            return temperature()
        case .fan:
            return fan()
        default:
            return .unavailable(metric, .sensorMissing)
        }
    }

    func cpuTemperature() -> MetricReading {
        guard reader.isAvailable else {
            return .unavailable(.temperature, missingReason)
        }
        guard let celsius = firstPlausibleTemperature(Self.cpuTemperatureKeys) else {
            return .unavailable(.temperature, missingReason)
        }
        return .temperature(celsius: celsius)
    }

    func gpuTemperature() -> MetricReading {
        guard reader.isAvailable else {
            return .unavailable(.temperature, missingReason)
        }
        guard let celsius = firstPlausibleTemperature(Self.gpuTemperatureKeys) else {
            return .unavailable(.temperature, missingReason)
        }
        return .temperature(celsius: celsius)
    }

    func temperature() -> MetricReading {
        let cpu = cpuTemperature()
        if cpu.isAvailable {
            return cpu
        }
        let gpu = gpuTemperature()
        return gpu.isAvailable ? gpu : cpu
    }

    func fan() -> MetricReading {
        guard reader.isAvailable else {
            return .unavailable(.fan, missingReason)
        }
        let declared = number(Self.fanCountKey).map { Int($0.rounded()) }
        if let declared, declared <= 0 {
            return .unavailable(.fan, isAppleSilicon ? .notSupportedOnThisMac : .sensorMissing)
        }
        let count = min(declared ?? 1, Self.maximumFanCount)
        var fastest: (rpm: Double, maximum: Double?)?
        for index in 0..<count {
            guard let rpm = number("F\(index)Ac"), Self.plausibleFanRPM.contains(rpm) else {
                continue
            }
            let maximum = number("F\(index)Mx").flatMap { Self.plausibleFanRPM.contains($0) && $0 > 0 ? $0 : nil }
            if fastest == nil || rpm > fastest!.rpm {
                fastest = (rpm, maximum)
            }
        }
        guard let fastest else {
            return .unavailable(.fan, missingReason)
        }
        return .fan(rpm: fastest.rpm, maximumRPM: fastest.maximum)
    }

    private var missingReason: MetricUnavailableReason {
        isAppleSilicon ? .notSupportedOnThisMac : .sensorMissing
    }

    private func number(_ key: String) -> Double? {
        reader.readKey(key).flatMap(SMCDecoder.number)
    }

    private func firstPlausibleTemperature(_ keys: [String]) -> Double? {
        for key in keys {
            if let celsius = number(key), celsius > Self.plausibleTemperature.lowerBound, celsius <= Self.plausibleTemperature.upperBound {
                return celsius
            }
        }
        return nil
    }
}
