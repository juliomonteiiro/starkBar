import XCTest
@testable import StarkBarCore

final class RealSensorsSmokeTests: XCTestCase {
    private func requireOptIn() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["STARKBAR_REAL_SENSORS"] == "1", "defina STARKBAR_REAL_SENSORS=1 para ler os sensores reais")
    }

    private func describe(_ reading: MetricReading) -> String {
        switch reading.state {
        case let .available(value):
            return "\(value.raw) (\(value.unit.rawValue), normalizado \(value.normalized.map { String($0) } ?? "nil"), secundario \(value.secondaryRaw.map { String($0) } ?? "nil"), carregando \(value.isCharging))"
        case let .unavailable(reason):
            return "indisponivel: \(reason.rawValue)"
        }
    }

    func testReadsRealSystemMetrics() throws {
        try requireOptIn()
        let sampler = MacMetricsSampler()
        _ = sampler.sampleAll(SystemMetric.defaultOrder)
        Thread.sleep(forTimeInterval: 1.0)
        let snapshot = sampler.sampleAll(SystemMetric.defaultOrder)
        for metric in SystemMetric.defaultOrder {
            print("[sensores-reais] \(metric.rawValue): \(describe(snapshot.reading(for: metric)))")
        }

        let smc = SystemSMCReader()
        let thermal = ThermalSampler(reader: smc)
        print("[sensores-reais] appleSilicon=\(HardwareTraits.isAppleSilicon) smcDisponivel=\(smc.isAvailable)")
        print("[sensores-reais] temperatura CPU: \(describe(thermal.cpuTemperature()))")
        print("[sensores-reais] temperatura GPU: \(describe(thermal.gpuTemperature()))")
        for key in ThermalSampler.cpuTemperatureKeys + ThermalSampler.gpuTemperatureKeys + [ThermalSampler.fanCountKey, "F0Ac", "F0Mx"] {
            let value = smc.readKey(key)
            let decoded = value.flatMap(SMCDecoder.number).map { String($0) } ?? "nil"
            print("[sensores-reais] chave \(key): tipo=\(value?.dataType ?? "ausente") valor=\(decoded)")
        }
        let accelerators = SystemIORegistryReader().acceleratorStatistics() ?? []
        for (index, statistics) in accelerators.enumerated() {
            let keys = GPUUsageSampler.utilizationKeys.compactMap { key in statistics[key].map { "\(key)=\($0)" } }
            print("[sensores-reais] acelerador \(index): \(keys.joined(separator: ", "))")
        }

        XCTAssertEqual(snapshot.availableReadings.count + snapshot.unavailableReadings.count, SystemMetric.allCases.count)
        if let memory = snapshot.reading(for: .memory).value {
            XCTAssertTrue((0...100).contains(memory.raw))
        }
        if let storage = snapshot.reading(for: .storage).value {
            XCTAssertTrue((0...100).contains(storage.raw))
        }
        if let cpu = snapshot.reading(for: .cpu).value {
            XCTAssertTrue((0...100).contains(cpu.raw))
        }
    }
}
