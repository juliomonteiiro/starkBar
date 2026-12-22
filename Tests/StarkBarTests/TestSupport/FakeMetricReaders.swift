import Foundation
@testable import StarkBarCore

final class FakeHostStatistics: HostStatisticsReading, @unchecked Sendable {
    private let lock = NSLock()
    private var ticks: [CPUCoreTicks]?
    private var memory: MemoryStatistics?
    private var physical: UInt64?
    private var pressure: Int?

    init(ticks: [CPUCoreTicks]? = nil, memory: MemoryStatistics? = nil, physical: UInt64? = nil, pressure: Int? = nil) {
        self.ticks = ticks
        self.memory = memory
        self.physical = physical
        self.pressure = pressure
    }

    func setTicks(_ value: [CPUCoreTicks]?) {
        lock.withLock { ticks = value }
    }

    func cpuTicks() -> [CPUCoreTicks]? {
        lock.withLock { ticks }
    }

    func memoryStatistics() -> MemoryStatistics? {
        lock.withLock { memory }
    }

    func physicalMemoryBytes() -> UInt64? {
        lock.withLock { physical }
    }

    func memoryPressureLevel() -> Int? {
        lock.withLock { pressure }
    }
}

final class FakeVolumeCapacity: VolumeCapacityReading, @unchecked Sendable {
    let capacity: VolumeCapacity?

    init(_ capacity: VolumeCapacity?) {
        self.capacity = capacity
    }

    func primaryVolumeCapacity() -> VolumeCapacity? {
        capacity
    }
}

final class FakeNetworkCounters: NetworkCountersReading, @unchecked Sendable {
    private let lock = NSLock()
    private var interfaces: [NetworkInterfaceCounters]?

    init(_ interfaces: [NetworkInterfaceCounters]?) {
        self.interfaces = interfaces
    }

    func set(_ value: [NetworkInterfaceCounters]?) {
        lock.withLock { interfaces = value }
    }

    func interfaceCounters() -> [NetworkInterfaceCounters]? {
        lock.withLock { interfaces }
    }
}

final class FakePowerSources: PowerSourceReading, @unchecked Sendable {
    let sources: [PowerSourceInfo]?

    init(_ sources: [PowerSourceInfo]?) {
        self.sources = sources
    }

    func powerSources() -> [PowerSourceInfo]? {
        sources
    }
}

final class FakeIORegistry: IORegistryReading, @unchecked Sendable {
    let accelerators: [[String: Double]]?

    init(_ accelerators: [[String: Double]]?) {
        self.accelerators = accelerators
    }

    func acceleratorStatistics() -> [[String: Double]]? {
        accelerators
    }
}

final class FakeSMC: SMCReading, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: SMCValue]
    private var requested: [String] = []
    let isAvailable: Bool

    init(isAvailable: Bool = true, values: [String: SMCValue] = [:]) {
        self.isAvailable = isAvailable
        self.values = values
    }

    var requestedKeys: [String] {
        lock.withLock { requested }
    }

    func readKey(_ key: String) -> SMCValue? {
        lock.withLock {
            requested.append(key)
            return values[key]
        }
    }

    static func sp78(_ celsius: Double) -> SMCValue {
        let fixed = Int16(clamping: Int((celsius * 256).rounded()))
        let raw = UInt16(bitPattern: fixed)
        return SMCValue(dataType: "sp78", bytes: [UInt8(raw >> 8), UInt8(raw & 0xFF)])
    }

    static func fpe2(_ value: Double) -> SMCValue {
        let raw = UInt16(clamping: Int((value * 4).rounded()))
        return SMCValue(dataType: "fpe2", bytes: [UInt8(raw >> 8), UInt8(raw & 0xFF)])
    }

    static func flt(_ value: Float) -> SMCValue {
        let bits = value.bitPattern
        return SMCValue(dataType: "flt ", bytes: [UInt8(bits & 0xFF), UInt8(bits >> 8 & 0xFF), UInt8(bits >> 16 & 0xFF), UInt8(bits >> 24 & 0xFF)])
    }

    static func ui8(_ value: UInt8) -> SMCValue {
        SMCValue(dataType: "ui8 ", bytes: [value])
    }
}

final class StepClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: TimeInterval
    private let step: TimeInterval

    init(start: TimeInterval = 100, step: TimeInterval = 0) {
        current = start
        self.step = step
    }

    func advance(by seconds: TimeInterval) {
        lock.withLock { current += seconds }
    }

    func now() -> TimeInterval {
        lock.withLock {
            defer { current += step }
            return current
        }
    }
}
