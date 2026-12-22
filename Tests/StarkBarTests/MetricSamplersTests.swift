import XCTest
@testable import StarkBarCore

final class CPUUsageSamplerTests: XCTestCase {
    func testFirstReadingIsNotYetSampledAndDeltaProducesUsage() {
        let host = FakeHostStatistics(ticks: [CPUCoreTicks(user: 100, system: 100, idle: 800), CPUCoreTicks(user: 0, system: 0, idle: 1_000)])
        let clock = StepClock()
        let sampler = CPUUsageSampler(reader: host, clock: { clock.now() })

        XCTAssertEqual(sampler.sample().unavailableReason, .notYetSampled)

        clock.advance(by: 2)
        host.setTicks([CPUCoreTicks(user: 150, system: 150, idle: 900), CPUCoreTicks(user: 0, system: 0, idle: 1_000)])
        let reading = sampler.sample()
        XCTAssertEqual(reading.value?.raw ?? -1, 50, accuracy: 0.001)
        XCTAssertEqual(reading.normalized ?? -1, 0.5, accuracy: 0.0001)
    }

    func testCounterWrapAroundIsHandled() {
        let host = FakeHostStatistics(ticks: [CPUCoreTicks(user: UInt32.max - 9, system: 0, idle: 0)])
        let clock = StepClock()
        let sampler = CPUUsageSampler(reader: host, clock: { clock.now() })
        _ = sampler.sample()
        clock.advance(by: 1)
        host.setTicks([CPUCoreTicks(user: 10, system: 0, idle: 20)])
        XCTAssertEqual(sampler.sample().value?.raw ?? -1, 100.0 * 20 / 40, accuracy: 0.001)
    }

    func testUnavailableWhenHostReadsNothing() {
        let sampler = CPUUsageSampler(reader: FakeHostStatistics(ticks: nil), clock: { 1 })
        XCTAssertEqual(sampler.sample().unavailableReason, .sensorMissing)
    }

    func testCoreCountChangeAndStaleBaselineRestartTheBaseline() {
        let host = FakeHostStatistics(ticks: [CPUCoreTicks(user: 1, system: 1, idle: 1)])
        let clock = StepClock()
        let sampler = CPUUsageSampler(reader: host, clock: { clock.now() })
        _ = sampler.sample()
        clock.advance(by: 1)
        host.setTicks([CPUCoreTicks(user: 2, system: 2, idle: 2), CPUCoreTicks(user: 2, system: 2, idle: 2)])
        XCTAssertEqual(sampler.sample().unavailableReason, .notYetSampled)
        clock.advance(by: CPUUsageSampler.staleBaselineSeconds + 1)
        host.setTicks([CPUCoreTicks(user: 9, system: 9, idle: 9), CPUCoreTicks(user: 9, system: 9, idle: 9)])
        XCTAssertEqual(sampler.sample().unavailableReason, .notYetSampled)
        clock.advance(by: 1)
        host.setTicks([CPUCoreTicks(user: 19, system: 9, idle: 9), CPUCoreTicks(user: 9, system: 9, idle: 19)])
        XCTAssertEqual(sampler.sample().value?.raw ?? -1, 50, accuracy: 0.001)
    }

    func testIdleOnlyDeltaIsZeroAndNoDeltaIsNotYetSampled() {
        let host = FakeHostStatistics(ticks: [CPUCoreTicks(user: 5, system: 5, idle: 5)])
        let clock = StepClock()
        let sampler = CPUUsageSampler(reader: host, clock: { clock.now() })
        _ = sampler.sample()
        clock.advance(by: 1)
        XCTAssertEqual(sampler.sample().unavailableReason, .notYetSampled)
        clock.advance(by: 1)
        host.setTicks([CPUCoreTicks(user: 5, system: 5, idle: 25)])
        XCTAssertEqual(sampler.sample().value?.raw ?? -1, 0, accuracy: 0.001)
    }
}

final class MemoryUsageSamplerTests: XCTestCase {
    private let statistics = MemoryStatistics(pageSize: 4_096, internalPages: 600, purgeablePages: 100, wiredPages: 200, compressedPages: 100)

    func testUsedIsAppPlusWiredPlusCompressedOverPhysicalMemory() {
        let host = FakeHostStatistics(memory: statistics, physical: 4_096 * 2_000, pressure: 2)
        let reading = MemoryUsageSampler(reader: host).sample()
        XCTAssertEqual(reading.value?.raw ?? -1, 40, accuracy: 0.001)
        XCTAssertEqual(reading.normalized ?? -1, 0.4, accuracy: 0.0001)
        XCTAssertEqual(reading.value?.secondaryRaw, 2)
    }

    func testPressureIsOptional() {
        let host = FakeHostStatistics(memory: statistics, physical: 4_096 * 2_000, pressure: nil)
        XCTAssertNil(MemoryUsageSampler(reader: host).sample().value?.secondaryRaw)
    }

    func testUnavailableWithoutStatisticsOrMemorySize() {
        XCTAssertEqual(MemoryUsageSampler(reader: FakeHostStatistics(memory: nil, physical: 1_000)).sample().unavailableReason, .sensorMissing)
        XCTAssertEqual(MemoryUsageSampler(reader: FakeHostStatistics(memory: statistics, physical: nil)).sample().unavailableReason, .sensorMissing)
        XCTAssertEqual(MemoryUsageSampler(reader: FakeHostStatistics(memory: statistics, physical: 0)).sample().unavailableReason, .sensorMissing)
    }

    func testUsageAboveTotalIsClamped() {
        let host = FakeHostStatistics(memory: statistics, physical: 4_096 * 500)
        XCTAssertEqual(MemoryUsageSampler(reader: host).sample().value?.raw ?? -1, 100, accuracy: 0.001)
    }

    func testPurgeableLargerThanInternalDoesNotUnderflow() {
        let odd = MemoryStatistics(pageSize: 1, internalPages: 10, purgeablePages: 50, wiredPages: 5, compressedPages: 5)
        XCTAssertEqual(odd.usedBytes, 10)
    }
}

final class StorageUsageSamplerTests: XCTestCase {
    func testUsedFractionFromTotalAndAvailable() {
        let reader = FakeVolumeCapacity(VolumeCapacity(totalBytes: 1_000, availableBytes: 250))
        XCTAssertEqual(StorageUsageSampler(reader: reader).sample().value?.raw ?? -1, 75, accuracy: 0.001)
    }

    func testInvalidCapacitiesAreUnavailable() {
        XCTAssertEqual(StorageUsageSampler(reader: FakeVolumeCapacity(nil)).sample().unavailableReason, .sensorMissing)
        XCTAssertEqual(StorageUsageSampler(reader: FakeVolumeCapacity(VolumeCapacity(totalBytes: 0, availableBytes: 0))).sample().unavailableReason, .sensorMissing)
        XCTAssertEqual(StorageUsageSampler(reader: FakeVolumeCapacity(VolumeCapacity(totalBytes: 100, availableBytes: -1))).sample().unavailableReason, .sensorMissing)
    }

    func testAvailableAboveTotalIsClampedToZeroUsage() {
        let reader = FakeVolumeCapacity(VolumeCapacity(totalBytes: 100, availableBytes: 500))
        XCTAssertEqual(StorageUsageSampler(reader: reader).sample().value?.raw ?? -1, 0, accuracy: 0.001)
    }
}

final class NetworkRateSamplerTests: XCTestCase {
    func testRatePerSecondFromDeltasOfActiveInterfacesOnly() {
        let counters = FakeNetworkCounters([
            NetworkInterfaceCounters(name: "en0", inputBytes: 1_000, outputBytes: 500),
            NetworkInterfaceCounters(name: "lo0", isLoopback: true, inputBytes: 9_000_000, outputBytes: 9_000_000),
            NetworkInterfaceCounters(name: "en5", isUp: false, inputBytes: 10, outputBytes: 10),
            NetworkInterfaceCounters(name: "utun3", inputBytes: 0, outputBytes: 0)
        ])
        let clock = StepClock()
        let sampler = NetworkRateSampler(reader: counters, clock: { clock.now() })
        XCTAssertEqual(sampler.sample().unavailableReason, .notYetSampled)

        clock.advance(by: 2)
        counters.set([
            NetworkInterfaceCounters(name: "en0", inputBytes: 5_000, outputBytes: 1_500),
            NetworkInterfaceCounters(name: "lo0", isLoopback: true, inputBytes: 99_000_000, outputBytes: 99_000_000),
            NetworkInterfaceCounters(name: "en5", isUp: false, inputBytes: 1_000_000, outputBytes: 1_000_000),
            NetworkInterfaceCounters(name: "utun3", inputBytes: 8_000_000, outputBytes: 8_000_000)
        ])
        let value = sampler.sample().value
        XCTAssertEqual(value?.raw ?? -1, 2_000, accuracy: 0.001)
        XCTAssertEqual(value?.secondaryRaw ?? -1, 500, accuracy: 0.001)
        XCTAssertEqual(value?.unit, .bytesPerSecond)
    }

    func testSumsMultipleInterfacesAndIgnoresNewOnes() {
        let counters = FakeNetworkCounters([NetworkInterfaceCounters(name: "en0", inputBytes: 0, outputBytes: 0)])
        let clock = StepClock()
        let sampler = NetworkRateSampler(reader: counters, clock: { clock.now() })
        _ = sampler.sample()
        clock.advance(by: 1)
        counters.set([
            NetworkInterfaceCounters(name: "en0", inputBytes: 100, outputBytes: 10),
            NetworkInterfaceCounters(name: "en1", inputBytes: 700, outputBytes: 70)
        ])
        XCTAssertEqual(sampler.sample().value?.raw ?? -1, 100, accuracy: 0.001)
        clock.advance(by: 1)
        counters.set([
            NetworkInterfaceCounters(name: "en0", inputBytes: 200, outputBytes: 20),
            NetworkInterfaceCounters(name: "en1", inputBytes: 1_700, outputBytes: 170)
        ])
        XCTAssertEqual(sampler.sample().value?.raw ?? -1, 1_100, accuracy: 0.001)
    }

    func testThirtyTwoBitWrapAndCounterResetAreHandled() {
        XCTAssertEqual(NetworkRateSampler.delta(from: UInt64(UInt32.max) - 4, to: 5), 10)
        XCTAssertEqual(NetworkRateSampler.delta(from: UInt64(UInt32.max) + 100, to: 5), 0)
        XCTAssertEqual(NetworkRateSampler.delta(from: 5, to: 15), 10)
    }

    func testUnavailableWhenReaderFailsAndStaleBaselineRestarts() {
        let counters = FakeNetworkCounters(nil)
        let clock = StepClock()
        let sampler = NetworkRateSampler(reader: counters, clock: { clock.now() })
        XCTAssertEqual(sampler.sample().unavailableReason, .sensorMissing)
        counters.set([NetworkInterfaceCounters(name: "en0", inputBytes: 1, outputBytes: 1)])
        _ = sampler.sample()
        clock.advance(by: NetworkRateSampler.staleBaselineSeconds + 1)
        XCTAssertEqual(sampler.sample().unavailableReason, .notYetSampled)
    }

    func testNoActiveInterfacesYieldsZeroRate() {
        let counters = FakeNetworkCounters([])
        let clock = StepClock()
        let sampler = NetworkRateSampler(reader: counters, clock: { clock.now() })
        _ = sampler.sample()
        clock.advance(by: 1)
        let value = sampler.sample().value
        XCTAssertEqual(value?.raw, 0)
        XCTAssertEqual(value?.secondaryRaw, 0)
    }
}

final class BatterySamplerTests: XCTestCase {
    func testReportsFractionAndChargingForTheInternalBattery() {
        let reader = FakePowerSources([
            PowerSourceInfo(isInternalBattery: false, currentCapacity: 1, maxCapacity: 100),
            PowerSourceInfo(currentCapacity: 80, maxCapacity: 100, isCharging: true)
        ])
        let value = BatterySampler(reader: reader).sample().value
        XCTAssertEqual(value?.raw ?? -1, 80, accuracy: 0.001)
        XCTAssertEqual(value?.isCharging, true)
    }

    func testDesktopWithoutBatteryIsSensorMissing() {
        let reader = FakePowerSources([PowerSourceInfo(isInternalBattery: false, currentCapacity: 100, maxCapacity: 100)])
        XCTAssertEqual(BatterySampler(reader: reader).sample().unavailableReason, .sensorMissing)
        XCTAssertEqual(BatterySampler(reader: FakePowerSources([])).sample().unavailableReason, .sensorMissing)
        XCTAssertEqual(BatterySampler(reader: FakePowerSources(nil)).sample().unavailableReason, .sensorMissing)
    }

    func testAbsentOrInvalidBatteryIsUnavailable() {
        XCTAssertEqual(BatterySampler(reader: FakePowerSources([PowerSourceInfo(isPresent: false, currentCapacity: 50)])).sample().unavailableReason, .sensorMissing)
        XCTAssertEqual(BatterySampler(reader: FakePowerSources([PowerSourceInfo(currentCapacity: 50, maxCapacity: 0)])).sample().unavailableReason, .sensorMissing)
    }
}

final class GPUUsageSamplerTests: XCTestCase {
    func testUsesTheBusiestAcceleratorAndPrefersDeviceUtilization() {
        let reader = FakeIORegistry([
            ["Device Utilization %": 12, "GPU Core Utilization": 900_000_000],
            ["Device Utilization %": 37]
        ])
        XCTAssertEqual(GPUUsageSampler(reader: reader).sample().value?.raw ?? -1, 37, accuracy: 0.001)
    }

    func testFallbackVariantsAndNanosecondScale() {
        XCTAssertEqual(GPUUsageSampler.utilizationPercent(in: ["GPU Core Utilization": 250_000_000]) ?? -1, 25, accuracy: 0.001)
        XCTAssertEqual(GPUUsageSampler.utilizationPercent(in: ["hardwareUtilization": 8]) ?? -1, 8, accuracy: 0.001)
        XCTAssertEqual(GPUUsageSampler.utilizationPercent(in: ["GPU Activity(%)": 64]) ?? -1, 64, accuracy: 0.001)
        XCTAssertNil(GPUUsageSampler.utilizationPercent(in: ["Other": 4]))
        XCTAssertNil(GPUUsageSampler.utilizationPercent(in: ["Device Utilization %": -3]))
    }

    func testUnavailableWithoutAcceleratorsOrKnownKeys() {
        XCTAssertEqual(GPUUsageSampler(reader: FakeIORegistry(nil)).sample().unavailableReason, .sensorMissing)
        XCTAssertEqual(GPUUsageSampler(reader: FakeIORegistry([])).sample().unavailableReason, .sensorMissing)
        XCTAssertEqual(GPUUsageSampler(reader: FakeIORegistry([["Foo": 1]])).sample().unavailableReason, .sensorMissing)
    }

    func testOverRangeIsClamped() {
        let reader = FakeIORegistry([["Device Utilization %": 100]])
        XCTAssertEqual(GPUUsageSampler(reader: reader).sample().value?.raw ?? -1, 100, accuracy: 0.001)
    }
}

final class SMCDecoderTests: XCTestCase {
    func testDecodesSupportedTypes() {
        XCTAssertEqual(SMCDecoder.number(FakeSMC.sp78(45.5)) ?? -1, 45.5, accuracy: 0.001)
        XCTAssertEqual(SMCDecoder.number(FakeSMC.sp78(-5)) ?? 0, -5, accuracy: 0.001)
        XCTAssertEqual(SMCDecoder.number(FakeSMC.fpe2(1_999.5)) ?? -1, 1_999.5, accuracy: 0.001)
        XCTAssertEqual(SMCDecoder.number(FakeSMC.flt(52.25)) ?? -1, 52.25, accuracy: 0.001)
        XCTAssertEqual(SMCDecoder.number(FakeSMC.ui8(2)), 2)
        XCTAssertEqual(SMCDecoder.number(SMCValue(dataType: "ui16", bytes: [0x01, 0x02])), 258)
        XCTAssertEqual(SMCDecoder.number(SMCValue(dataType: "ui32", bytes: [0, 0, 1, 0])), 256)
    }

    func testRejectsShortUnknownAndNonFinite() {
        XCTAssertNil(SMCDecoder.number(SMCValue(dataType: "sp78", bytes: [1])))
        XCTAssertNil(SMCDecoder.number(SMCValue(dataType: "flt ", bytes: [0, 0, 0xC0])))
        XCTAssertNil(SMCDecoder.number(SMCValue(dataType: "xyz ", bytes: [1, 2, 3, 4])))
        XCTAssertNil(SMCDecoder.number(SMCValue(dataType: "flt ", bytes: [0, 0, 0x80, 0x7F])))
    }
}

final class ThermalSamplerTests: XCTestCase {
    func testCPUKeysAreTriedInPreferenceOrderAndFirstPlausibleWins() {
        let smc = FakeSMC(values: [
            "TC0D": FakeSMC.flt(150),
            "TC0E": FakeSMC.sp78(61),
            "TC0F": FakeSMC.sp78(70)
        ])
        let reading = ThermalSampler(reader: smc, isAppleSilicon: false).sample(.temperature)
        XCTAssertEqual(reading.value?.raw ?? -1, 61, accuracy: 0.01)
        XCTAssertEqual(smc.requestedKeys, ["TC0P", "TC0D", "TC0E"])
    }

    func testImplausibleOrZeroReadingsAreRejected() {
        let smc = FakeSMC(values: [
            "TC0P": FakeSMC.sp78(0),
            "TC0D": FakeSMC.flt(131),
            "TC0E": FakeSMC.sp78(-20),
            "TC0F": FakeSMC.flt(.nan),
            "TCXC": FakeSMC.flt(130)
        ])
        let sampler = ThermalSampler(reader: smc, isAppleSilicon: false)
        XCTAssertEqual(sampler.cpuTemperature().value?.raw ?? -1, 130, accuracy: 0.01)
        let none = ThermalSampler(reader: FakeSMC(values: ["TC0P": FakeSMC.sp78(0), "TC0D": FakeSMC.flt(200)]), isAppleSilicon: false)
        XCTAssertEqual(none.cpuTemperature().unavailableReason, .sensorMissing)
    }

    func testGPUKeysAndTemperatureFallbackToGPUWhenCPUMissing() {
        let smc = FakeSMC(values: ["TGDD": FakeSMC.sp78(55)])
        let sampler = ThermalSampler(reader: smc, isAppleSilicon: false)
        XCTAssertEqual(sampler.gpuTemperature().value?.raw ?? -1, 55, accuracy: 0.01)
        XCTAssertEqual(sampler.temperature().value?.raw ?? -1, 55, accuracy: 0.01)
        XCTAssertEqual(Array(smc.requestedKeys.dropFirst(3).prefix(6)), ThermalSampler.cpuTemperatureKeys)
    }

    func testAppleSiliconWithoutKeysIsNotSupported() {
        let sampler = ThermalSampler(reader: FakeSMC(values: [:]), isAppleSilicon: true)
        XCTAssertEqual(sampler.sample(.temperature).unavailableReason, .notSupportedOnThisMac)
        XCTAssertEqual(sampler.sample(.fan).unavailableReason, .notSupportedOnThisMac)
        let offline = ThermalSampler(reader: FakeSMC(isAvailable: false), isAppleSilicon: false)
        XCTAssertEqual(offline.sample(.temperature).unavailableReason, .sensorMissing)
        XCTAssertEqual(offline.sample(.fan).unavailableReason, .sensorMissing)
    }

    func testFanPicksFastestFanWithNormalization() {
        let smc = FakeSMC(values: [
            "FNum": FakeSMC.ui8(2),
            "F0Ac": FakeSMC.fpe2(1_800),
            "F0Mx": FakeSMC.fpe2(5_000),
            "F1Ac": FakeSMC.flt(2_400),
            "F1Mx": FakeSMC.flt(6_000)
        ])
        let reading = ThermalSampler(reader: smc, isAppleSilicon: false).sample(.fan)
        XCTAssertEqual(reading.value?.raw ?? -1, 2_400, accuracy: 0.01)
        XCTAssertEqual(reading.normalized ?? -1, 0.4, accuracy: 0.001)
    }

    func testFanlessMacAndImplausibleRPM() {
        let fanless = ThermalSampler(reader: FakeSMC(values: ["FNum": FakeSMC.ui8(0)]), isAppleSilicon: false)
        XCTAssertEqual(fanless.sample(.fan).unavailableReason, .sensorMissing)
        let broken = ThermalSampler(reader: FakeSMC(values: ["FNum": FakeSMC.ui8(1), "F0Ac": FakeSMC.flt(40_000)]), isAppleSilicon: false)
        XCTAssertEqual(broken.sample(.fan).unavailableReason, .sensorMissing)
    }

    func testFanWithoutCountKeyFallsBackToFirstFan() {
        let smc = FakeSMC(values: ["F0Ac": FakeSMC.fpe2(0)])
        XCTAssertEqual(ThermalSampler(reader: smc, isAppleSilicon: false).sample(.fan).value?.raw, 0)
    }

    func testOtherMetricsAreNotHandled() {
        XCTAssertEqual(ThermalSampler(reader: FakeSMC(), isAppleSilicon: false).sample(.cpu).unavailableReason, .sensorMissing)
    }
}

final class MacMetricsSamplerTests: XCTestCase {
    func testComposesEverySamplerWithInjectedReaders() {
        let host = FakeHostStatistics(
            ticks: [CPUCoreTicks(user: 0, system: 0, idle: 10)],
            memory: MemoryStatistics(pageSize: 1, internalPages: 50, purgeablePages: 0, wiredPages: 0, compressedPages: 0),
            physical: 100
        )
        let smc = FakeSMC(values: ["TC0P": FakeSMC.sp78(50), "FNum": FakeSMC.ui8(1), "F0Ac": FakeSMC.fpe2(2_000)])
        let sampler = MacMetricsSampler(
            cpu: CPUUsageSampler(reader: host, clock: { 1 }),
            memory: MemoryUsageSampler(reader: host),
            gpu: GPUUsageSampler(reader: FakeIORegistry([["Device Utilization %": 20]])),
            storage: StorageUsageSampler(reader: FakeVolumeCapacity(VolumeCapacity(totalBytes: 10, availableBytes: 5))),
            network: NetworkRateSampler(reader: FakeNetworkCounters([]), clock: { 1 }),
            battery: BatterySampler(reader: FakePowerSources([PowerSourceInfo(currentCapacity: 90)])),
            thermal: ThermalSampler(reader: smc, isAppleSilicon: false)
        )
        let snapshot = sampler.sampleAll(SystemMetric.allCases)
        XCTAssertEqual(snapshot.reading(for: .cpu).unavailableReason, .notYetSampled)
        XCTAssertEqual(snapshot.reading(for: .memory).value?.raw ?? -1, 50, accuracy: 0.001)
        XCTAssertEqual(snapshot.reading(for: .gpu).value?.raw ?? -1, 20, accuracy: 0.001)
        XCTAssertEqual(snapshot.reading(for: .storage).value?.raw ?? -1, 50, accuracy: 0.001)
        XCTAssertEqual(snapshot.reading(for: .temperature).value?.raw ?? -1, 50, accuracy: 0.01)
        XCTAssertEqual(snapshot.reading(for: .network).unavailableReason, .notYetSampled)
        XCTAssertEqual(snapshot.reading(for: .battery).value?.raw ?? -1, 90, accuracy: 0.001)
        XCTAssertEqual(snapshot.reading(for: .fan).value?.raw ?? -1, 2_000, accuracy: 0.01)
    }
}
